$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent $ProjectRoot
$PackageDir = Join-Path $RepoRoot "安装包"
$Version = (Get-Content (Join-Path $ProjectRoot "package.json") | ConvertFrom-Json).version

Set-Location $ProjectRoot

if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
  throw "未找到 cargo。请先安装 Rust 工具链：https://rustup.rs/"
}

if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
  throw "未找到 npm。请先安装 Node.js。"
}

npm install
npm run tauri:build

New-Item -ItemType Directory -Force -Path $PackageDir | Out-Null

$BundleRoot = Join-Path $ProjectRoot "src-tauri\target\release\bundle"
$Artifacts = @()

$NsisDir = Join-Path $BundleRoot "nsis"
if (Test-Path $NsisDir) {
  $Artifacts += Get-ChildItem $NsisDir -Filter "*.exe" -File
}

$MsiDir = Join-Path $BundleRoot "msi"
if (Test-Path $MsiDir) {
  $Artifacts += Get-ChildItem $MsiDir -Filter "*.msi" -File
}

if ($Artifacts.Count -eq 0) {
  throw "Tauri build completed, but no Windows installer was found under $BundleRoot."
}

foreach ($Artifact in $Artifacts) {
  $Extension = $Artifact.Extension.ToLowerInvariant()
  $Kind = if ($Extension -eq ".exe") { "windows-installer" } else { "windows-msi" }
  $Target = Join-Path $PackageDir ("Seqra-$Version-$Kind$Extension")
  Copy-Item $Artifact.FullName $Target -Force
  Write-Host "Copied $Target"
}
