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
    $statuses = @("vllm", "vllm-cpu") | ForEach-Object {
        docker inspect $_ --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' 2>$null
    }
    $attempts++
    if ($statuses -contains "unhealthy" -or $attempts -ge 180) {
        docker compose logs --tail 100 vllm vllm-cpu
        throw "A vLLM service failed to become healthy."
    }
} while ($statuses -ne "healthy")

& "$PSScriptRoot\health.ps1"
