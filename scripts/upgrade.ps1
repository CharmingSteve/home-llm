$ErrorActionPreference = "Stop"

if (-not (Test-Path ".env")) {
    throw "Missing .env. Copy .env.example to .env first."
}

Write-Host "Pulling configured images..."
docker compose pull
if ($LASTEXITCODE -ne 0) {
    throw "docker compose pull failed."
}

Write-Host "Recreating services..."
docker compose up -d
if ($LASTEXITCODE -ne 0) {
    throw "docker compose up failed."
}

Write-Host "Waiting for vLLM health..."
$attempts = 0
do {
    Start-Sleep -Seconds 10
    $status = docker inspect vllm --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' 2>$null
    $attempts++
    if ($status -eq "unhealthy" -or $attempts -ge 30) {
        docker compose logs --tail 100 vllm
        throw "vLLM failed to become healthy."
    }
} while ($status -ne "healthy")

& "$PSScriptRoot\health.ps1"
