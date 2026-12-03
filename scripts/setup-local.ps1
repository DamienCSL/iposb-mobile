# Wire Flutter app to local iposb-api (Laravel) for mobile testing.
param(
    [string]$ApiRoot = "http://127.0.0.1:8000",
    [string]$IposbApiDir = "D:\iposb source code\iposb-api"
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Resolve-Path (Join-Path $here "..")
Set-Location $root

Write-Host "IPOSB mobile - local setup" -ForegroundColor Cyan
Write-Host "Project: $root"

if (-not (Test-Path ".env")) {
    Copy-Item ".env.example" ".env"
    Write-Host "Created .env from .env.example"
}

$apiUrl = "$ApiRoot/api"
(Get-Content ".env") `
    -replace '(?m)^DRIVER_API_URL=.*', "DRIVER_API_URL=$apiUrl" `
    -replace '(?m)^USE_DRIVER_API=.*', 'USE_DRIVER_API=true' `
    | Set-Content ".env" -Encoding UTF8
Write-Host "DRIVER_API_URL=$apiUrl"

# Suggest LAN IP for physical devices
try {
    $lan = Get-NetIPAddress -AddressFamily IPv4 |
        Where-Object { $_.IPAddress -notmatch '^127\.' -and $_.PrefixOrigin -ne 'WellKnown' } |
        Select-Object -First 1 -ExpandProperty IPAddress
    if ($lan) {
        Write-Host ""
        Write-Host "Physical phone testing:" -ForegroundColor Yellow
        Write-Host "  1. In .env set: DRIVER_API_URL=http://${lan}:8000/api"
        Write-Host "  2. Start API:  cd `"$IposbApiDir`"; php artisan serve --host=0.0.0.0 --port=8000"
        Write-Host "  3. Allow Windows Firewall inbound on port 8000"
    }
} catch {
    # optional
}

Write-Host ""
Write-Host "Checking API health at $ApiRoot/api/health ..."
try {
    $r = Invoke-RestMethod -Uri "$ApiRoot/api/health" -TimeoutSec 5
    if ($r.ok) {
        Write-Host "  OK  database=$($r.database)" -ForegroundColor Green
    } else {
        Write-Host "  WARN  API returned ok=false" -ForegroundColor Yellow
    }
} catch {
    Write-Host "  API not reachable. Start iposb-api first:" -ForegroundColor Yellow
    Write-Host "    cd `"$IposbApiDir`""
    Write-Host "    php artisan serve --host=127.0.0.1 --port=8000"
    Write-Host '    For phone on Wi-Fi: php artisan serve --host=0.0.0.0 --port=8000'
}

Write-Host ""
Write-Host "Installing Flutter packages..."
flutter pub get

Write-Host ""
Write-Host "Run the ALL-MODULES testing app (full restart after .env changes):" -ForegroundColor Cyan
Write-Host "  .\scripts\run-dev.ps1 -Device windows"
Write-Host "  .\scripts\run-dev.ps1          # Android emulator / phone"
Write-Host "  .\scripts\build-dev-apk.ps1    # one APK with every role"
Write-Host ""
Write-Host "On login: tap a test account, or Open Test Lab to switch roles."
Write-Host "Demo: customer / driver / dispatcher / droppoint @iposb.demo — or hubmgr01 / admin"
