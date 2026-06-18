# Start xiaoma-planner-lan-server
# Run from the server directory, e.g.:
#   cd D:\帝王洁具（品牌部）\xiaoma-planner-server\server
#   .\scripts\start-server.ps1

$ErrorActionPreference = "Stop"

Write-Host "[xiaoma-planner-lan-server] starting..." -ForegroundColor Cyan

if (-not (Test-Path "package.json")) {
    Write-Error "请从 server 目录运行此脚本。当前目录: $PWD"
    exit 1
}

if (-not (Test-Path "node_modules")) {
    Write-Host "[setup] npm install ..." -ForegroundColor Yellow
    npm install
}

Write-Host "[server] npm start ..." -ForegroundColor Green
npm start
