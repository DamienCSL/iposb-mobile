# Build the single all-roles APK for smooth phone testing.
#   .\scripts\build-dev-apk.ps1
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $root

Write-Host "Building IPOSB Dev (all modules) APK..." -ForegroundColor Cyan
Select-String -Path ".env" -Pattern "DRIVER_API" | ForEach-Object { Write-Host "  $($_.Line)" }

flutter pub get
flutter build apk --release --flavor dev

$apk = Join-Path $root "build\app\outputs\flutter-apk\app-dev-release.apk"
$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
if (Test-Path $apk) {
    Copy-Item $apk (Join-Path $dist "iposb-dev.apk") -Force
    Write-Host ""
    Write-Host "APK: $dist\iposb-dev.apk" -ForegroundColor Green
    Write-Host "Install this one APK - Test Lab on login switches every role." -ForegroundColor Yellow
} else {
    Write-Host "Build failed - APK not found" -ForegroundColor Red
    exit 1
}
