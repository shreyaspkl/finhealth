param(
  [string]$BaseHref = '/'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$env:Path = "D:\dev\flutter\bin;$env:Path"
flutter build web --release --no-web-resources-cdn --base-href $BaseHref

$web = Join-Path $root 'build\web'

# Flutter 3.50's generated bootstrap registers a service worker that unregisters
# itself. We use our own worker, registered from index.html, so remove the
# deprecated registration from the generated bootstrap.
$bootstrapPath = Join-Path $web 'flutter_bootstrap.js'
$bootstrap = Get-Content $bootstrapPath -Raw
$bootstrap = $bootstrap -replace 'serviceWorkerSettings:\s*\{[^}]*\},?', ''
Set-Content -Path $bootstrapPath -Value $bootstrap -NoNewline
Remove-Item (Join-Path $web 'flutter_service_worker.js') -Force -ErrorAction SilentlyContinue

$files = Get-ChildItem $web -Recurse -File |
  Where-Object { $_.Name -ne 'precache-manifest.json' -and $_.Name -ne 'flutter_service_worker.js' } |
  ForEach-Object {
    $_.FullName.Substring($web.Length + 1).Replace('\', '/')
  } |
  Sort-Object

$urls = @('./') + @($files | ForEach-Object { "./$_" })
$urls = $urls | Select-Object -Unique
$manifest = $urls | ConvertTo-Json
Set-Content -Path (Join-Path $web 'precache-manifest.json') -Value $manifest -Encoding UTF8

Write-Host "Prepared $($urls.Count) precache entries." -ForegroundColor Green
