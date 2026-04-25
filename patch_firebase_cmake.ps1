# Run this after "flutter clean" to fix Firebase C++ SDK CMake version warning.
# Then run "flutter run -d windows" again.

$cmakePath = "build\windows\x64\extracted\firebase_cpp_sdk_windows\CMakeLists.txt"
$fullPath = Join-Path $PSScriptRoot $cmakePath

if (-not (Test-Path $fullPath)) {
    Write-Host "Firebase SDK not extracted yet. Run 'flutter run -d windows' first (it will extract the SDK)." -ForegroundColor Yellow
    exit 0
}

$content = Get-Content $fullPath -Raw
if ($content -match 'cmake_minimum_required\(VERSION 3\.1\)') {
    $content = $content -replace 'cmake_minimum_required\(VERSION 3\.1\)', 'cmake_minimum_required(VERSION 3.10)'
    Set-Content $fullPath -Value $content -NoNewline
    Write-Host "Patched Firebase CMakeLists.txt (3.1 -> 3.10)." -ForegroundColor Green
} else {
    Write-Host "Firebase CMakeLists.txt already patched or different version." -ForegroundColor Gray
}
