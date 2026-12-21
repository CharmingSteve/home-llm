param(
    [switch]$Gateway
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path ".env")) {
    throw "Missing .env. Copy .env.example to .env and set the required values."
}

$profiles = @()
if ($Gateway) {
    $profiles += @("--profile", "gateway")
}

docker compose @profiles up -d
if ($LASTEXITCODE -ne 0) {
    throw "docker compose up failed."
}

Write-Host "Services started."
docker compose @profiles ps
