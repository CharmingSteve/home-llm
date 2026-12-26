param(
    [ValidateSet(
        "default-0.6b",
        "coder-abliterated-1.5b",
        "josiefied-abliterated-1.5b",
        "llama3.2-abliterated-3b",
        "qwen3-heretic-4b",
        "coder-abliterated-0.5b"
    )]
    [string]$Model = "coder-abliterated-1.5b"
)

$ErrorActionPreference = "Stop"

if ($Model -eq "qwen3-heretic-4b") {
    throw "The 4B Heretic AWQ download is preserved, but vLLM 0.35.0 cannot allocate KV-cache blocks for it on this 4 GiB GPU. Use coder-abliterated-1.5b instead."
}

$presets = @{
    "default-0.6b" = @{
        Model = "Qwen/Qwen3-0.6B"
        Tokenizer = "Qwen/Qwen3-0.6B"
        Context = 4096
        GpuMemory = "0.70"
    }
    "coder-abliterated-1.5b" = @{
        Model = "/models/inference/coder-abliterated-1.5b"
        Tokenizer = "/models/inference/coder-abliterated-1.5b"
        Context = 2048
        GpuMemory = "0.75"
    }
    "josiefied-abliterated-1.5b" = @{
        Model = "/models/inference/josiefied-abliterated-1.5b"
        Tokenizer = "/models/inference/josiefied-abliterated-1.5b"
        Context = 2048
        GpuMemory = "0.75"
    }
    "llama3.2-abliterated-3b" = @{
        Model = "/models/inference/llama3.2-abliterated-3b"
        Tokenizer = "/models/inference/llama3.2-abliterated-3b"
        Context = 384
        GpuMemory = "0.78"
    }
    "qwen3-heretic-4b" = @{
        Model = "/models/inference/qwen3-heretic-4b"
        Tokenizer = "/models/inference/qwen3-heretic-4b"
        Context = 512
        GpuMemory = "0.78"
    }
    "coder-abliterated-0.5b" = @{
        Model = "/models/inference/coder-abliterated-0.5b"
        Tokenizer = "/models/inference/coder-abliterated-0.5b"
        Context = 2048
        GpuMemory = "0.75"
    }
}

if (-not (Test-Path ".env")) {
    throw "Missing .env. Copy .env.example to .env first."
}

$preset = $presets[$Model]
$modelArgument = $preset.Model
if ($modelArgument -like "/models/*" -and -not (Test-Path (Join-Path $PWD.Path ($modelArgument -replace '^/', '').Replace('/', '\')))) {
    throw "Model files are missing. Run .\scripts\download-models.ps1 -Model $Model first."
}

$values = @{
    VLLM_MODEL = $modelArgument
    VLLM_TOKENIZER = $preset.Tokenizer
    VLLM_GPU_MEMORY_UTILIZATION = $preset.GpuMemory
    VLLM_MAX_MODEL_LEN = $preset.Context
    VLLM_MAX_NUM_SEQS = 1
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

Write-Host "Switching vLLM to $($preset.Model) with $($preset.Context) tokens..."
docker compose up -d --force-recreate vllm
if ($LASTEXITCODE -ne 0) {
    throw "Failed to recreate vLLM."
}

Write-Host "Waiting for vLLM to become healthy..."
$attempts = 0
do {
    Start-Sleep -Seconds 10
    $status = docker inspect vllm --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' 2>$null
    $attempts++
    $fatalLog = docker compose logs --since 2m vllm 2>$null |
        Select-String -Pattern "Engine core initialization failed|CUDA out of memory|less than desired GPU memory utilization" |
        Select-Object -Last 1
    if ($fatalLog) {
        docker compose logs --tail 100 vllm
        throw "vLLM failed during model initialization. Adjust the preset's VRAM or context setting and retry."
    }
    if ($status -eq "unhealthy" -or $attempts -ge 30) {
        docker compose logs --tail 100 vllm
        throw "The selected model did not become healthy. The cache is retained for another attempt."
    }
} while ($status -ne "healthy")

& "$PSScriptRoot\health.ps1"
