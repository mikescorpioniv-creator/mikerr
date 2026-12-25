# Checkpoint-Progress.ps1 - snapshot small progress files to the vm-progress branch.
# Sources: Documents, Desktop, and workspace\progress (whichever exist).
# Files over $MaxFileMB are skipped (GitHub hard limit is 100 MB per file).
# The vm-progress branch is a snapshot-only branch: it is force-pushed each run.
param([int]$MaxFileMB = 90)
$ErrorActionPreference = 'Continue'
$ws = $env:GITHUB_WORKSPACE
if (-not $ws) { $ws = (Get-Location).Path }
$stage = Join-Path $ws 'vm-progress'
$sources = [ordered]@{
    'Documents'         = (Join-Path $env:USERPROFILE 'Documents')
    'Desktop'           = (Join-Path $env:USERPROFILE 'Desktop')
    'WorkspaceProgress' = (Join-Path $ws 'progress')
}
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$maxBytes = $MaxFileMB * 1MB
$copied = 0; $skipped = 0
foreach ($label in $sources.Keys) {
    $src = $sources[$label]
    if (-not (Test-Path -LiteralPath $src)) { continue }
    Get-ChildItem -LiteralPath $src -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
        # Skip junction/symlink targets (e.g. Documents\My Music -> Music): they cause
        # duplicate copies and EPERM errors, and are covered via their real folders.
        $skip = [bool]($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
        if (-not $skip) {
            $p = $_.DirectoryName
            while ($p -and $p.Length -ge $src.Length) {
                try { if ((Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { $skip = $true; break } } catch {}
                if ($p -eq $src) { break }
                $p = Split-Path -Path $p -Parent
            }
        }
        if ($skip) { $script:skipped++; return }
        if ($_.Length -gt $maxBytes) { $script:skipped++; return }
        $rel = $_.FullName.Substring($src.Length).TrimStart('\')
        $dest = Join-Path (Join-Path $stage $label) $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Path $dest -Parent) | Out-Null
        Copy-Item -LiteralPath $_.FullName -Destination $dest -Force -ErrorAction SilentlyContinue
        $script:copied++
    }
}
Write-Host "checkpoint staged: $copied files copied, $skipped skipped (over $MaxFileMB MB)"
Push-Location -LiteralPath $ws
try {
    git config user.name 'github-actions[bot]'
    git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
    git add -A -- vm-progress
    $status = git status --porcelain -- vm-progress
    if (-not $status) { Write-Host 'no progress changes to checkpoint'; return }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    git commit -m "vm progress checkpoint $stamp run $env:GITHUB_RUN_NUMBER"
    git push --force origin HEAD:vm-progress
    Write-Host "checkpoint pushed to branch vm-progress ($stamp)"
} catch {
    Write-Host "checkpoint failed: $($_.Exception.Message)"
} finally {
    Pop-Location
}
