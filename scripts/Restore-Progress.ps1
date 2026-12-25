# Restore-Progress.ps1 - restore the latest vm-progress snapshot into Documents/Desktop/workspace\progress.
# No-op (with a message) when the vm-progress branch does not exist yet.
$ErrorActionPreference = 'Continue'
$ws = $env:GITHUB_WORKSPACE
if (-not $ws) { $ws = (Get-Location).Path }
Push-Location -LiteralPath $ws
try {
    $ref = git ls-remote --heads origin vm-progress
    if (-not $ref) { Write-Host 'no vm-progress branch yet - nothing to restore'; return }
    git fetch origin vm-progress
    git checkout origin/vm-progress -- vm-progress
    $stage = Join-Path $ws 'vm-progress'
    $map = [ordered]@{
        'Documents'         = (Join-Path $env:USERPROFILE 'Documents')
        'Desktop'           = (Join-Path $env:USERPROFILE 'Desktop')
        'WorkspaceProgress' = (Join-Path $ws 'progress')
    }
    foreach ($label in $map.Keys) {
        $src = Join-Path $stage $label
        if (-not (Test-Path -LiteralPath $src)) { continue }
        $dst = $map[$label]
        New-Item -ItemType Directory -Force -Path $dst | Out-Null
        Copy-Item -Path (Join-Path $src '*') -Destination $dst -Recurse -Force -ErrorAction Continue
        Write-Host "restored $label -> $dst"
    }
    Write-Host 'progress restore complete'
} catch {
    Write-Host "restore failed (continuing without it): $($_.Exception.Message)"
} finally {
    Pop-Location
}
