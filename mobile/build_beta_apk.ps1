# LINGO AI — 1-Command Closed Beta Release APK Builder (Android ARM64 / Redmi 13C)
# Usage:
#   1. Copy `env.prod.example.json` -> `env.prod.json` and fill your Render HTTPS URL + Supabase public keys.
#   2. Run: .\build_beta_apk.ps1

$ErrorActionPreference = "Stop"

$envFile = Join-Path $PSScriptRoot "env.prod.json"
if (-not (Test-Path $envFile)) {
    Write-Host "[ERROR] Khong tim thay file: $envFile" -ForegroundColor Red
    Write-Host "Hay copy tu env.prod.example.json sang env.prod.json va dien du thong tin truoc khi build." -ForegroundColor Yellow
    exit 1
}

try {
    $cfg = Get-Content -Raw $envFile | ConvertFrom-Json
} catch {
    Write-Host "[ERROR] File env.prod.json khong hop le (loi cu phap JSON)." -ForegroundColor Red
    exit 1
}

$backendUrl = ($cfg.BACKEND_BASE_URL -as [string]).Trim()
$supaUrl    = ($cfg.SUPABASE_URL -as [string]).Trim()
$supaAnon   = ($cfg.SUPABASE_ANON_KEY -as [string]).Trim()

if (-not $backendUrl -or -not $backendUrl.StartsWith("https://") -or $backendUrl -match "YOUR_|example") {
    Write-Host "[ERROR] BACKEND_BASE_URL phai la dia chi HTTPS that (vi du: https://lingo-ai-backend.onrender.com)." -ForegroundColor Red
    exit 1
}

if (-not $supaUrl -or -not $supaUrl.StartsWith("https://") -or $supaUrl -match "YOUR_") {
    Write-Host "[ERROR] SUPABASE_URL chua duoc dien dung (https://<ref>.supabase.co)." -ForegroundColor Red
    exit 1
}

if (-not $supaAnon -or $supaAnon.Length -lt 20 -or $supaAnon -match "YOUR_") {
    Write-Host "[ERROR] SUPABASE_ANON_KEY chua duoc dien dung." -ForegroundColor Red
    exit 1
}

Write-Host "[OK] Cau hinh env.prod.json hop le. Dang build Release APK (split-per-abi)..." -ForegroundColor Green

Push-Location $PSScriptRoot
try {
    flutter build apk --release --split-per-abi --dart-define-from-file=env.prod.json
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] flutter build apk that bai (exit code $LASTEXITCODE)." -ForegroundColor Red
        exit $LASTEXITCODE
    }
} finally {
    Pop-Location
}

$apkPath = Join-Path $PSScriptRoot "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
if (Test-Path $apkPath) {
    $sizeMb = [Math]::Round((Get-Item $apkPath).Length / 1MB, 2)
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "BUILD THANH CONG! File APK gui tester (Redmi 13C / ARM64):" -ForegroundColor Green
    Write-Host "  $apkPath ($sizeMb MB)" -ForegroundColor White
    Write-Host "============================================================" -ForegroundColor Cyan
} else {
    Write-Host "[WARN] Build hoan tat nhung khong tim thay $apkPath. Kiem tra thu muc build\app\outputs\flutter-apk\" -ForegroundColor Yellow
}
