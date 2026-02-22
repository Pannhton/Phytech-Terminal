#!/usr/bin/env pwsh
# setup_thai_fonts.ps1
# Downloads NotoSansThai fonts required for Thai language support in CyberTerm
# Run this script once before building the app.

Write-Host "CyberTerm - Thai Font Setup" -ForegroundColor Cyan
Write-Host "================================" -ForegroundColor Cyan

$fontsDir = Join-Path $PSScriptRoot "assets\fonts"

# Create fonts directory if missing
if (-not (Test-Path $fontsDir)) {
    New-Item -ItemType Directory -Path $fontsDir -Force | Out-Null
    Write-Host "Created: $fontsDir" -ForegroundColor Green
}

$fonts = @(
    @{
        Name = "NotoSansThai-Regular.ttf"
        Url  = "https://github.com/google/fonts/raw/main/ofl/notosansthai/NotoSansThai%5Bwdth%2Cwght%5D.ttf"
        Alt  = "https://fonts.gstatic.com/s/notosansthai/v25/iJWnBXeUZi_OHPqn4wq6hQ2_hbJ1xyN9wd43SofpAtgv.ttf"
    },
    @{
        Name = "NotoSansThai-Bold.ttf"
        Url  = "https://fonts.gstatic.com/s/notosansthai/v25/iJWnBXeUZi_OHPqn4wq6hQ2_hbJ1xyN9wd43SofpAtgv.ttf"
        Alt  = "https://github.com/google/fonts/raw/main/ofl/notosansthai/NotoSansThai%5Bwdth%2Cwght%5D.ttf"
    }
)

foreach ($font in $fonts) {
    $dest = Join-Path $fontsDir $font.Name
    if (Test-Path $dest) {
        Write-Host "Already exists: $($font.Name)" -ForegroundColor Yellow
        continue
    }

    Write-Host "Downloading $($font.Name)..." -NoNewline
    try {
        Invoke-WebRequest -Uri $font.Url -OutFile $dest -ErrorAction Stop
        Write-Host " OK" -ForegroundColor Green
    } catch {
        Write-Host " FAILED (trying alt URL)" -ForegroundColor Red
        if ($font.Alt) {
            try {
                Invoke-WebRequest -Uri $font.Alt -OutFile $dest -ErrorAction Stop
                Write-Host "  Alt download OK" -ForegroundColor Green
            } catch {
                Write-Host "  Alt also failed. Please download manually from:" -ForegroundColor Red
                Write-Host "  https://fonts.google.com/noto/specimen/Noto+Sans+Thai" -ForegroundColor Yellow
            }
        }
    }
}

if (-not (Test-Path (Join-Path $fontsDir 'NotoSansThai-Bold.ttf')) -and (Test-Path (Join-Path $fontsDir 'NotoSansThai-Regular.ttf'))) {
    Copy-Item -Force (Join-Path $fontsDir 'NotoSansThai-Regular.ttf') (Join-Path $fontsDir 'NotoSansThai-Bold.ttf')
    Write-Host "Copied Regular to Bold as fallback" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Done! Now run: flutter pub get && flutter run -d windows" -ForegroundColor Cyan
Write-Host ""
Write-Host "NOTE: Windows has built-in Thai fonts (Leelawadee UI, Tahoma) that" -ForegroundColor Gray
Write-Host "      CyberTerm will use as fallback even without the downloaded fonts." -ForegroundColor Gray
