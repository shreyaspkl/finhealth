$ErrorActionPreference = 'Stop'
$chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
$root = Split-Path -Parent $PSScriptRoot
$html = Join-Path $root 'assets\branding\icon.html'
$icons = Join-Path $root 'web\icons'
New-Item -ItemType Directory -Force -Path $icons | Out-Null

# Render the 1024 master from the SVG source.
$master = Join-Path $root 'assets\branding\finhealth-icon-1024.png'
& $chrome --headless=new --disable-gpu --hide-scrollbars `
  --run-all-compositor-stages-before-draw --virtual-time-budget=1500 `
  --force-device-scale-factor=1 --window-size=1024,1024 `
  --screenshot="$master" "file:///$($html -replace '\\','/')" | Out-Null

Add-Type -AssemblyName System.Drawing
$source = [System.Drawing.Image]::FromFile($master)

function New-Png([int]$size, [string]$target) {
  $bitmap = New-Object System.Drawing.Bitmap($size, $size)
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $graphics.DrawImage($source, 0, 0, $size, $size)
  $bitmap.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
  $graphics.Dispose()
  $bitmap.Dispose()
}

# PWA + iOS
New-Png 512 (Join-Path $icons 'Icon-512.png')
New-Png 512 (Join-Path $icons 'Icon-maskable-512.png')
New-Png 192 (Join-Path $icons 'Icon-192.png')
New-Png 192 (Join-Path $icons 'Icon-maskable-192.png')
New-Png 180 (Join-Path $icons 'apple-touch-icon.png')
New-Png 64 (Join-Path $root 'web\favicon.png')

# In-app logo for the install guide and app bars
New-Png 512 (Join-Path $root 'assets\branding\fintrack-logo.png')

# Android launcher icons (legacy PNG mipmaps already referenced by the manifest)
$res = Join-Path $root 'android\app\src\main\res'
New-Png 48 (Join-Path $res 'mipmap-mdpi\ic_launcher.png')
New-Png 72 (Join-Path $res 'mipmap-hdpi\ic_launcher.png')
New-Png 96 (Join-Path $res 'mipmap-xhdpi\ic_launcher.png')
New-Png 144 (Join-Path $res 'mipmap-xxhdpi\ic_launcher.png')
New-Png 192 (Join-Path $res 'mipmap-xxxhdpi\ic_launcher.png')

$source.Dispose()
Write-Host 'Generated web, iOS and Android icons.' -ForegroundColor Green
