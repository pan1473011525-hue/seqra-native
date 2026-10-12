# Native Windows packaging. Uses the same versions and artifacts as macOS.
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent $ProjectRoot
$PackageDir = Join-Path $RepoRoot "安装包"
$Version = (Get-Content -Raw -Encoding UTF8 (Join-Path $ProjectRoot "package.json") | ConvertFrom-Json).version
$TauriVersion = (Get-Content -Raw -Encoding UTF8 (Join-Path $ProjectRoot "src-tauri\tauri.conf.json") | ConvertFrom-Json).version
$MacProject = Get-Content -Raw -Encoding UTF8 (Join-Path $RepoRoot "native-mac\Seqra.xcodeproj\project.pbxproj")
$MacVersionMatch = [regex]::Match($MacProject, 'MARKETING_VERSION = ([^;]+);')
if (-not $MacVersionMatch.Success -or $MacVersionMatch.Groups[1].Value -ne $Version -or $TauriVersion -ne $Version) {
  throw "Windows, Tauri and Mac release versions must match."
}
$Target = "x86_64-pc-windows-msvc"
$ReleaseDir = Join-Path $ProjectRoot "src-tauri\target\$Target\release"
$PortableSource = Join-Path $ReleaseDir "seqra-windows-tauri.exe"
$InstallerSource = Join-Path $ReleaseDir "bundle\nsis\Seqra_${Version}_x64-setup.exe"
$PortableName = "Seqra-$Version-windows-portable"
$Stage = Join-Path $PackageDir (".seqra-package-" + [Guid]::NewGuid().ToString("N"))

function Invoke-CheckedNative {
  param([string]$Program, [string[]]$Arguments)
  & $Program @Arguments
  if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE. No packages were published." }
}
foreach ($Tool in @("cargo.exe", "rustup.exe", "npm.cmd")) {
  if (-not (Get-Command $Tool -ErrorAction SilentlyContinue)) { throw "Required tool is missing: $Tool" }
}
$StartDirectory = Get-Location
try {
  Set-Location $ProjectRoot
  Invoke-CheckedNative "npm.cmd" @("ci")
  & (Join-Path $PSScriptRoot "prepare-lan-server-runtime.ps1")
  Invoke-CheckedNative "rustup.exe" @("target", "add", $Target)
  # Never accept an installer left by an earlier successful build.
  if (Test-Path -LiteralPath $InstallerSource) { Remove-Item -LiteralPath $InstallerSource -Force }
  Invoke-CheckedNative "npm.cmd" @("run", "tauri:build", "--", "--target", $Target)
  foreach ($Artifact in @($PortableSource, $InstallerSource)) {
    if (-not (Test-Path -LiteralPath $Artifact -PathType Leaf)) { throw "Expected production artifact was not created: $Artifact" }
  }
  New-Item -ItemType Directory -Force -Path $PackageDir, $Stage | Out-Null
  $PortableStage = Join-Path $Stage $PortableName
  New-Item -ItemType Directory -Force -Path (Join-Path $PortableStage "resources") | Out-Null
  Copy-Item -LiteralPath $PortableSource -Destination (Join-Path $PortableStage "Seqra.exe")
  Copy-Item -LiteralPath (Join-Path $ProjectRoot "src-tauri\resources\lan-server") -Destination (Join-Path $PortableStage "resources\lan-server") -Recurse
  foreach ($Relative in @("Seqra.exe", "resources\lan-server\node\node.exe", "resources\lan-server\server\src\index.js", "resources\lan-server\server\node_modules\better-sqlite3\build\Release\better_sqlite3.node")) {
    if (-not (Test-Path -LiteralPath (Join-Path $PortableStage $Relative) -PathType Leaf)) { throw "Portable resource is missing: $Relative" }
  }
  $PrivateFiles = @(Get-ChildItem -LiteralPath $PortableStage -File -Recurse | Where-Object { $_.Extension -in @(".sqlite", ".db", ".pem", ".key") })
  if ($PrivateFiles.Count -gt 0) { throw "Private database or certificate files were found in the package staging directory." }
  $ZipStage = Join-Path $Stage "$PortableName.zip"
  Compress-Archive -LiteralPath $PortableStage -DestinationPath $ZipStage -CompressionLevel Optimal
  $InstallerStage = Join-Path $Stage "Seqra-$Version-windows-installer.exe"
  Copy-Item -LiteralPath $InstallerSource -Destination $InstallerStage
  $PortableTarget = Join-Path $PackageDir $PortableName
  if (Test-Path -LiteralPath $PortableTarget) { Remove-Item -LiteralPath $PortableTarget -Recurse -Force }
  Move-Item -LiteralPath $PortableStage -Destination $PortableTarget
  Move-Item -LiteralPath $ZipStage -Destination (Join-Path $PackageDir "$PortableName.zip") -Force
  Move-Item -LiteralPath $InstallerStage -Destination (Join-Path $PackageDir "Seqra-$Version-windows-installer.exe") -Force
  Write-Host "Portable directory: $PortableTarget"
  Write-Host "Portable ZIP: $(Join-Path $PackageDir "$PortableName.zip")"
  Write-Host "Installer: $(Join-Path $PackageDir "Seqra-$Version-windows-installer.exe")"
} finally {
  Set-Location $StartDirectory
  if (Test-Path -LiteralPath $Stage) { Remove-Item -LiteralPath $Stage -Recurse -Force }
}
