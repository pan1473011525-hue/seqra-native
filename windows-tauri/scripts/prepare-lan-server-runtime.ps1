# Stages the same pinned Windows x64 runtime used by the macOS cross build.
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent $ProjectRoot
$Runtime = Join-Path $ProjectRoot "src-tauri\resources\lan-server"
$Cache = Join-Path $ProjectRoot ".cache"
$Config = Get-Content -Raw -Encoding UTF8 (Join-Path $PSScriptRoot "windows-runtime.json") | ConvertFrom-Json
$NodeVersion = [string]$Config.nodeVersion
$SqliteVersion = [string]$Config.sqliteVersion
if ($NodeVersion -notmatch '^v22\.\d+\.\d+$' -or $SqliteVersion -notmatch '^\d+\.\d+\.\d+$') {
  throw "The runtime configuration must specify Node 22 and a concrete SQLite release."
}
$NodeFile = "node-$NodeVersion-win-x64.zip"
$SqliteFile = "better-sqlite3-v$SqliteVersion-node-v127-win32-x64.tar.gz"
$Stage = Join-Path $Cache ("runtime-stage-" + [Guid]::NewGuid().ToString("N"))
$Unpack = Join-Path $Cache ("runtime-unpack-" + [Guid]::NewGuid().ToString("N"))
$Previous = "$Runtime.previous"

function Invoke-CheckedNative {
  param([string]$Program, [string[]]$Arguments)
  & $Program @Arguments
  if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE." }
}

function Get-VerifiedDownload {
  param([string]$Url, [string]$Target, [string]$Sha256)
  if ($Sha256 -notmatch '^[0-9a-fA-F]{64}$') { throw "Missing SHA-256 for $Url" }
  if (Test-Path -LiteralPath $Target) {
    if ((Get-FileHash -LiteralPath $Target -Algorithm SHA256).Hash -ieq $Sha256) { return }
    Remove-Item -LiteralPath $Target -Force
  }
  $Partial = "$Target.download"
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Partial
    if ((Get-FileHash -LiteralPath $Partial -Algorithm SHA256).Hash -ine $Sha256) { throw "SHA-256 mismatch for $Url" }
    Move-Item -LiteralPath $Partial -Destination $Target -Force
  } finally {
    if (Test-Path -LiteralPath $Partial) { Remove-Item -LiteralPath $Partial -Force }
  }
}

foreach ($Tool in @("npm.cmd", "tar.exe")) {
  if (-not (Get-Command $Tool -ErrorAction SilentlyContinue)) { throw "Required tool is missing: $Tool" }
}
New-Item -ItemType Directory -Force -Path $Cache, $Stage, $Unpack | Out-Null
$StartDirectory = Get-Location
try {
  $NodeArchive = Join-Path $Cache $NodeFile
  $SqliteArchive = Join-Path $Cache $SqliteFile
  Get-VerifiedDownload "https://nodejs.org/dist/$NodeVersion/$NodeFile" $NodeArchive ([string]$Config.nodeSha256)
  Get-VerifiedDownload "https://github.com/WiseLibs/better-sqlite3/releases/download/v$SqliteVersion/$SqliteFile" $SqliteArchive ([string]$Config.sqliteSha256)
  Expand-Archive -LiteralPath $NodeArchive -DestinationPath $Unpack
  New-Item -ItemType Directory -Force -Path (Join-Path $Stage "node"), (Join-Path $Stage "server") | Out-Null
  Copy-Item -LiteralPath (Join-Path $Unpack "node-$NodeVersion-win-x64\node.exe") -Destination (Join-Path $Stage "node\node.exe")
  # An explicit source whitelist prevents local DBs, TLS keys and credentials
  # from entering either the installer or the portable directory.
  foreach ($Entry in @("src", "scripts", "package.json", "package-lock.json", "README.md")) {
    Copy-Item -LiteralPath (Join-Path $RepoRoot "server\$Entry") -Destination (Join-Path $Stage "server\$Entry") -Recurse
  }
  Set-Location (Join-Path $Stage "server")
  Invoke-CheckedNative "npm.cmd" @("ci", "--omit=dev", "--ignore-scripts", "--no-audit", "--no-fund")
  $InstalledSqlite = Get-Content -Raw -Encoding UTF8 "node_modules\better-sqlite3\package.json" | ConvertFrom-Json
  if ($InstalledSqlite.version -ne $SqliteVersion) { throw "Pinned SQLite binary does not match package-lock.json." }
  Invoke-CheckedNative "tar.exe" @("-xzf", $SqliteArchive, "-C", $Unpack)
  $SqliteOutput = Join-Path $Stage "server\node_modules\better-sqlite3\build\Release"
  New-Item -ItemType Directory -Force -Path $SqliteOutput | Out-Null
  Copy-Item -LiteralPath (Join-Path $Unpack "build\Release\better_sqlite3.node") -Destination (Join-Path $SqliteOutput "better_sqlite3.node")
  $NodeExe = Join-Path $Stage "node\node.exe"
  $ActualVersion = & $NodeExe --version
  if ($LASTEXITCODE -ne 0 -or $ActualVersion -ne $NodeVersion) { throw "Staged Node runtime failed version verification." }
  Invoke-CheckedNative $NodeExe @("-e", "const D=require('better-sqlite3');const d=new D(':memory:');if(d.prepare('select 42 as value').get().value!==42)process.exit(1);d.close();")
  Set-Location $StartDirectory
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Runtime) | Out-Null
  if (Test-Path -LiteralPath $Previous) { Remove-Item -LiteralPath $Previous -Recurse -Force }
  if (Test-Path -LiteralPath $Runtime) { Move-Item -LiteralPath $Runtime -Destination $Previous }
  try { Move-Item -LiteralPath $Stage -Destination $Runtime }
  catch {
    if (Test-Path -LiteralPath $Previous) { Move-Item -LiteralPath $Previous -Destination $Runtime }
    throw
  }
  if (Test-Path -LiteralPath $Previous) { Remove-Item -LiteralPath $Previous -Recurse -Force }
  Write-Host "Prepared and verified Windows LAN runtime: $Runtime"
} finally {
  Set-Location $StartDirectory
  if (Test-Path -LiteralPath $Stage) { Remove-Item -LiteralPath $Stage -Recurse -Force }
  if (Test-Path -LiteralPath $Unpack) { Remove-Item -LiteralPath $Unpack -Recurse -Force }
}
