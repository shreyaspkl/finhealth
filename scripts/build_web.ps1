param(
  [string]$BaseHref = '/'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$env:Path = "D:\dev\flutter\bin;$env:Path"
flutter build web --release --no-web-resources-cdn --base-href $BaseHref
if ($LASTEXITCODE -ne 0) {
  throw 'flutter build web failed; build\web was not updated.'
}

$web = Join-Path $root 'build\web'

# Flutter 3.50's generated bootstrap registers a service worker that unregisters
# itself. We use our own worker, registered from index.html, so remove the
# deprecated registration from the generated bootstrap.
$bootstrapPath = Join-Path $web 'flutter_bootstrap.js'
$bootstrap = Get-Content $bootstrapPath -Raw
$bootstrap = $bootstrap -replace 'serviceWorkerSettings:\s*\{[^}]*\},?', ''
Set-Content -Path $bootstrapPath -Value $bootstrap -NoNewline
Remove-Item (Join-Path $web 'flutter_service_worker.js') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $web 'precache_manifest.json') -Force -ErrorAction SilentlyContinue
Copy-Item (Join-Path $root 'web\.nojekyll') (Join-Path $web '.nojekyll') -Force

# Cache-first needs a per-build cache name, otherwise a deploy keeps serving the
# previous main.dart.js forever. Derive it from the compiled bundle.
$mainJs = Join-Path $web 'main.dart.js'
$buildId = (Get-FileHash $mainJs -Algorithm SHA256).Hash.Substring(0, 8).ToLowerInvariant()
$swPath = Join-Path $web 'service_worker.js'
$sw = Get-Content $swPath -Raw
$sw = $sw -replace "const CACHE = '[^']*';", "const CACHE = 'finhealth-$buildId';"
Set-Content -Path $swPath -Value $sw -NoNewline
Write-Host "Service worker cache: finhealth-$buildId"

# Flutter ships CanvasKit for every renderer plus symbol maps. Keep the two
# builds browsers actually request (default and chromium; iOS Safari and Chrome
# pick chromium via WebCodecs) and drop the wasm/paragraph/wimp variants and
# symbol maps, which are ~20 MB nobody loads in a JS build.
Get-ChildItem (Join-Path $web 'canvaskit') -Directory -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -ne 'chromium' } |
  Remove-Item -Recurse -Force
Get-ChildItem (Join-Path $web 'canvaskit') -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -ne 'canvaskit.js' -and $_.Name -ne 'canvaskit.wasm' } |
  Remove-Item -Force
Get-ChildItem $web -Recurse -File -Include '*.symbols', '*.map' -ErrorAction SilentlyContinue |
  Remove-Item -Force

# Precache every asset the app needs, but not the 1.35 MB license dump or debug
# maps. Assets fetched before the worker takes control are not cached by the
# fetch handler, so a shell-only precache would break the offline guarantee.
$files = Get-ChildItem $web -Recurse -File -Force |
  Where-Object {
    $_.Name -ne 'precache-manifest.json' -and
    $_.Name -ne 'precache_manifest.json' -and
    $_.Name -ne 'service_worker.js' -and
    $_.Name -ne 'NOTICES' -and
    $_.Extension -ne '.symbols' -and
    $_.Extension -ne '.map' -and
    $_.FullName -notmatch '\\canvaskit\\'
  } |
  ForEach-Object {
    $_.FullName.Substring($web.Length + 1).Replace('\', '/')
  } |
  Sort-Object

$urls = @('./') + @($files | ForEach-Object { "./$_" })
$urls = $urls | Select-Object -Unique
$manifest = $urls | ConvertTo-Json
$manifestPath = Join-Path $web 'precache-manifest.json'
[System.IO.File]::WriteAllText($manifestPath, $manifest, (New-Object System.Text.UTF8Encoding($false)))

# Cache-first needs a per-build cache name, otherwise a deploy keeps serving the
# previous main.dart.js forever. The id must cover the precache list too: if it
# only hashed the bundle, a deploy that changes assets would leave the old
# worker (and its old cache) in place because the worker bytes never changed.
$mainJs = Join-Path $web 'main.dart.js'
$buildId = (Get-FileHash $mainJs -Algorithm SHA256).Hash.Substring(0, 8).ToLowerInvariant()
$manifestId = (Get-FileHash $manifestPath -Algorithm SHA256).Hash.Substring(0, 8).ToLowerInvariant()
$swPath = Join-Path $web 'service_worker.js'
$sw = Get-Content $swPath -Raw
$sw = $sw -replace "const CACHE = '[^']*';", "const CACHE = 'finhealth-$buildId-$manifestId';"
Set-Content -Path $swPath -Value $sw -NoNewline
Write-Host "Service worker cache: finhealth-$buildId-$manifestId"

$totalMb = [math]::Round((Get-ChildItem $web -Recurse -File | Measure-Object Length -Sum).Sum / 1MB, 2)
Write-Host "Prepared $($urls.Count) precache entries. Publish size: $totalMb MB" -ForegroundColor Green


