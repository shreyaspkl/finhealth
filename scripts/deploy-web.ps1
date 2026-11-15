param(
  [Parameter(Mandatory = $true)][string]$RepoUrl,
  [string]$BaseHref,
  [switch]$SkipTests
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$env:Path = "D:\dev\flutter\bin;$env:Path"

# Derive /<repo>/ from https://github.com/<user>/<repo>.git
$repoName = [System.IO.Path]::GetFileNameWithoutExtension(($RepoUrl -replace '\.git$', ''))
if (-not $BaseHref) { $BaseHref = "/$repoName/" }
if (-not $BaseHref.StartsWith('/') -or -not $BaseHref.EndsWith('/')) {
  throw "BaseHref must start and end with '/'. Got: $BaseHref"
}

Write-Host "Repo:      $RepoUrl"
Write-Host "Base href: $BaseHref"

if (-not $SkipTests) {
  flutter analyze
  if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
  flutter test
  if ($LASTEXITCODE -ne 0) { throw 'flutter test failed' }
}

powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build_web.ps1') -BaseHref $BaseHref
if ($LASTEXITCODE -ne 0) { throw 'web build failed' }

$web = Join-Path $root 'build\web'
$publish = Join-Path $root 'build\pages-publish'
if (Test-Path $publish) { Remove-Item $publish -Recurse -Force }
New-Item -ItemType Directory -Force -Path $publish | Out-Null
Copy-Item (Join-Path $web '*') $publish -Recurse -Force
Copy-Item (Join-Path $web '.nojekyll') $publish -Force

git -C $publish init --quiet
git -C $publish checkout -b gh-pages --quiet
git -C $publish add -A
git -C $publish -c user.name='FinHealth deploy' -c user.email='deploy@localhost' commit -m "Deploy FinHealth web build" --quiet
git -C $publish push --force $RepoUrl gh-pages
if ($LASTEXITCODE -ne 0) {
  throw "git push to $RepoUrl failed. Authenticate first: run 'git credential-manager github login' or push once from a terminal and complete the browser sign-in."
}

# The site must never change URL: a different path means different browser
# storage, and the installed app would look empty.
$slug = $RepoUrl -replace '^https?://github\.com/', '' -replace '\.git$', ''
$parts = $slug.Split('/')
if ($parts.Count -ne 2) { throw "Expected https://github.com/<user>/<repo>.git, got: $RepoUrl" }
$site = "https://$($parts[0]).github.io/$($parts[1])/"
Write-Host ""
Write-Host "Pushed gh-pages. Site: $site" -ForegroundColor Green
Write-Host "Enable Pages (Settings -> Pages -> Deploy from branch -> gh-pages / root) if it is not already on."
