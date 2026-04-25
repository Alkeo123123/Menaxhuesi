# Copies the generated kernel_blob.bin into the ephemeral folder used by debug runs.
# Usage: pwsh .\tools\fix_kernel_blob_fixed.ps1

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = Split-Path -Parent $scriptDir
$search = Get-ChildItem "$projectRoot\\build\\windows" -Recurse -Filter kernel_blob.bin -ErrorAction SilentlyContinue | Select-Object -First 1
if ($null -eq $search) {
    Write-Host "kernel_blob.bin not found under $projectRoot\\build\\windows. Run a build first." -ForegroundColor Yellow
    exit 1
}
$destDir = Join-Path $projectRoot "build\windows\flutter\ephemeral"
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
$destPath = Join-Path $destDir "kernel_blob.bin"
Copy-Item $search.FullName -Destination $destPath -Force
Write-Host "Copied kernel_blob.bin to" $destPath -ForegroundColor Green
exit 0
