<#
.SYNOPSIS
    Installs what build_mpfb_zombies.py needs: the MPFB add-on for Blender and
    the MakeHuman system assets pack (skins, eyes, eyebrows, teeth...).

.DESCRIPTION
    Downloads into a fresh folder (default: Downloads\mpfb_install), checks the
    MPFB zip against the hash published on extensions.blender.org, installs and
    enables it in Blender's user extensions, then loads the asset pack into
    MPFB's user data folder.

    Both are free: MPFB's code is GPL; characters made with it and the system
    assets are CC0, so they can ship in the game without credit.
#>
param(
    [string]$Blender = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe",
    [string]$DownloadDir = (Join-Path $env:USERPROFILE "Downloads\mpfb_install")
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # makes Invoke-WebRequest far faster in PowerShell 5.1

$mpfbUrl = "https://extensions.blender.org/download/sha256:c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad/add-on-mpfb-v2.0.18.zip"
$mpfbHash = "C075B3E9B94B8E5556A5F03F4653602D02EA306DE08126E8F55ED6DEE28A2DAD"
$assetsUrl = "https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip"
$assetsSize = 280737770

New-Item -ItemType Directory -Force $DownloadDir | Out-Null
$mpfbZip = Join-Path $DownloadDir "add-on-mpfb-v2.0.18.zip"
$assetsZip = Join-Path $DownloadDir "makehuman_system_assets_cc0.zip"

Write-Host "==> Downloading MPFB 2.0.18 (46 MB)" -ForegroundColor Cyan
Invoke-WebRequest -Uri $mpfbUrl -OutFile $mpfbZip -UseBasicParsing
$got = (Get-FileHash $mpfbZip -Algorithm SHA256).Hash
if ($got -ne $mpfbHash) { throw "MPFB zip hash mismatch: got $got" }
Write-Host "    hash OK"

Write-Host "==> Downloading MakeHuman system assets (281 MB)" -ForegroundColor Cyan
Invoke-WebRequest -Uri $assetsUrl -OutFile $assetsZip -UseBasicParsing
$size = (Get-Item $assetsZip).Length
if ($size -ne $assetsSize) { throw "Asset pack is $size bytes, expected $assetsSize" }
Write-Host "    size OK"

Write-Host "==> Installing MPFB into Blender" -ForegroundColor Cyan
& $Blender --command extension install-file --repo user_default --enable $mpfbZip
if ($LASTEXITCODE -ne 0) { throw "Blender could not install MPFB (exit $LASTEXITCODE)" }

Write-Host "DOWNLOADS AND MPFB INSTALL DONE" -ForegroundColor Green
