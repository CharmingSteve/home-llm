param(
    [ValidateSet(
        "qwen3-4b-abliterated-v2",
        "qwen3-8b-heretic"
    )]
    [string]$Model = "qwen3-4b-abliterated-v2"
)

$ErrorActionPreference = "Stop"

$presets = @{
    "qwen3-4b-abliterated-v2" = @{
        Path = "/models/inference/qwen3-4b-abliterated-v2"
        Model = "huihui-ai/Huihui-Qwen3-4B-abliterated-v2"
    }
    "qwen3-8b-heretic" = @{
        Path = "/models/inference/qwen3-8b-heretic"
        Model = "saidutta69/Qwen3-8B-heretic"
    }
}

if (-not (Test-Path ".env")) {
    throw "Missing .env. Copy .env.example to .env first."
}

$preset = $presets[$Model]
$hostPath = Join-Path $PWD.Path ($preset.Path -replace '^/', '').Replace('/', '\')
if (-not (Test-Path $hostPath)) {
    throw "Model files are missing. Run .\scripts\download-models.ps1 -Model $Model first."
}

$values = @{
    VLLM_CPU_MODEL = $preset.Path
    VLLM_CPU_TOKENIZER = $preset.Path
}

$lines = @(Get-Content ".env")
foreach ($key in $values.Keys) {
    $replacement = "$key=$($values[$key])"
    $keyPattern = "^{0}=" -f [regex]::Escape($key)
    if ($lines | Where-Object { $_ -match $keyPattern }) {
        $lines = $lines | ForEach-Object {
            if ($_ -match $keyPattern) { $replacement } else { $_ }
        }
    } else {
        $lines += $replacement
    }
}
Set-Content -Path ".env" -Value $lines

Write-Host "Switching the CPU vLLM service to $($preset.Model)..."
docker compose up -d --force-recreate vllm-cpu
if ($LASTEXITCODE -ne 0) {
    throw "Failed to recreate vllm-cpu."
}

Write-Host "Waiting for vLLM CPU to become healthy. This can take several minutes."
$attempts = 0
do {
    Start-Sleep -Seconds 15
    $status = docker inspect vllm-cpu --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' 2>$null
    $attempts++
    if ($status -eq "unhealthy" -or $attempts -ge 120) {
        docker compose logs --tail 150 vllm-cpu
        throw "The selected CPU model did not become healthy."
    }
} while ($status -ne "healthy")

$apiKeyLine = Get-Content ".env" |
    Where-Object { $_ -match '^VLLM_CPU_API_KEY=' } |
    Select-Object -Last 1
if (-not $apiKeyLine) {
    throw "VLLM_CPU_API_KEY is missing from .env."
}
$headers = @{
    Authorization = "Bearer $($apiKeyLine.Substring($apiKeyLine.IndexOf('=') + 1))"
}

Invoke-RestMethod http://127.0.0.1:8001/v1/models -Headers $headers |
    Select-Object -ExpandProperty data |
    Format-Table id, max_model_len, owned_by -AutoSize
