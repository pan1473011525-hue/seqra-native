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

$ReleaseDir = Join-Path $ProjectRoot "src-tauri\target\release"
$PortableSource = Join-Path $ReleaseDir "seqra-windows-tauri.exe"
if (-not (Test-Path $PortableSource)) {
  throw "Tauri build completed, but no portable executable was found at $PortableSource."
}

$PortableTarget = Join-Path $PackageDir ("Seqra-$Version-windows-portable.exe")
Copy-Item $PortableSource $PortableTarget -Force
Write-Host "Copied portable: $PortableTarget"

$NsisDir = Join-Path $ReleaseDir "bundle\nsis"
$Artifacts = if (Test-Path $NsisDir) { @(Get-ChildItem $NsisDir -Filter "*.exe" -File) } else { @() }
if ($Artifacts.Count -eq 0) {
  throw "Tauri build completed, but no NSIS installer was found under $NsisDir."
}

$InstallerTarget = Join-Path $PackageDir ("Seqra-$Version-windows-installer.exe")
Copy-Item $Artifacts[0].FullName $InstallerTarget -Force
Write-Host "Copied installer: $InstallerTarget"
