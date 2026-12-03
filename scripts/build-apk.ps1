# Build release APKs (uses DRIVER_API_URL from .env).
#   .\scripts\build-apk.ps1                    # all-roles testing APK (default)
#   .\scripts\build-apk.ps1 -Flavors hub,station
#   .\scripts\build-apk.ps1 -AllRoles          # one APK per production role
param(
    [string[]]$Flavors = @("dev"),
    [switch]$AllRoles
)
if ($AllRoles) {
    $Flavors = @("customer", "hub", "station", "droppoint", "linehaul", "cargo", "courier")
}
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $root

Write-Host "Building Android APKs: $($Flavors -join ', ')" -ForegroundColor Cyan
Write-Host "API URL in .env:"
Select-String -Path ".env" -Pattern "DRIVER_API" | ForEach-Object { Write-Host "  $($_.Line)" }

flutter pub get

$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$failed = @()

foreach ($flavor in $Flavors) {
    Write-Host ""
    Write-Host "=== $flavor ===" -ForegroundColor Cyan
    flutter build apk --release --flavor $flavor
    $apk = Join-Path $root "build\app\outputs\flutter-apk\app-$flavor-release.apk"
    if ($LASTEXITCODE -eq 0 -and (Test-Path $apk)) {
        Copy-Item $apk (Join-Path $dist "iposb-$flavor.apk") -Force
    } else {
        $failed += $flavor
    }
}

Write-Host ""
Get-ChildItem $dist -Filter "iposb-*.apk" | ForEach-Object { Write-Host "  $($_.FullName)" -ForegroundColor Green }
if ($failed.Count -gt 0) {
    Write-Host "Failed: $($failed -join ', ')" -ForegroundColor Red
    exit 1
}
Write-Host ""
Write-Host "Each APK installs side by side (own package id and launcher name) and only accepts its own roles." -ForegroundColor Yellow
