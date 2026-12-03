# Run the all-roles testing build (one app, every module).
#   .\scripts\run-dev.ps1
#   .\scripts\run-dev.ps1 -d windows
#   .\scripts\run-dev.ps1 -d chrome
param(
    [string]$Device = ""
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $root

Write-Host "IPOSB Dev (all modules) → flavor=dev" -ForegroundColor Cyan
Select-String -Path ".env" -Pattern "DRIVER_API" -ErrorAction SilentlyContinue |
    ForEach-Object { Write-Host "  $($_.Line)" }

flutter pub get
if ($Device) {
    flutter run --flavor dev -d $Device
} else {
    flutter run --flavor dev
}
