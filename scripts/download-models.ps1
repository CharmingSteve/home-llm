param(
    [ValidateSet(
        "coder-abliterated-1.5b",
        "josiefied-abliterated-1.5b",
        "llama3.2-abliterated-3b",
        "qwen3-4b-abliterated-v2",
        "qwen3-8b-heretic",
        "qwen3-heretic-4b",
        "coder-abliterated-0.5b",
        "all"
    )]
    [string]$Model = "all"
)

$ErrorActionPreference = "Stop"

New-Item -ItemType Directory -Force -Path "models\huggingface" | Out-Null
New-Item -ItemType Directory -Force -Path "models\inference" | Out-Null

$models = @(
    @{
        Key = "coder-abliterated-1.5b"
        Model = "RichardErkhov/huihui-ai_-_Qwen2.5-Coder-1.5B-Instruct-abliterated-awq"
    },
    @{
        Key = "josiefied-abliterated-1.5b"
        Model = "RichardErkhov/Goekdeniz-Guelmez_-_Josiefied-Qwen2.5-1.5B-Instruct-abliterated-v1-awq"
    },
    @{
        Key = "llama3.2-abliterated-3b"
        Model = "RichardErkhov/huihui-ai_-_Llama-3.2-3B-Instruct-abliterated-awq"
    },
    @{
        Key = "qwen3-4b-abliterated-v2"
        Model = "huihui-ai/Huihui-Qwen3-4B-abliterated-v2"
        AllowPatterns = @("*.safetensors", "*.json", "*.txt", "*.model", "README.md")
    },
    @{
        Key = "qwen3-8b-heretic"
        Model = "saidutta69/Qwen3-8B-heretic"
        AllowPatterns = @("*.safetensors", "*.json", "*.txt", "*.model", "README.md")
    },
    @{
        Key = "qwen3-heretic-4b"
        Model = "tooolz/Qwen3-4B-Instruct-2507-heretic-AWQ-4bit-g64"
    },
    @{
        Key = "coder-abliterated-0.5b"
        Model = "RichardErkhov/huihui-ai_-_Qwen2.5-Coder-0.5B-Instruct-abliterated-awq"
    }
)

$selected = if ($Model -eq "all") {
    $models
} else {
    $models | Where-Object Key -eq $Model
}

foreach ($entry in $selected) {
    Write-Host "Downloading $($entry.Model)..."
    $repoLiteral = $entry.Model.Replace("\", "\\").Replace("'", "\'")
    $keyLiteral = $entry.Key.Replace("\", "\\").Replace("'", "\'")
    $patternArgument = if ($entry.AllowPatterns) {
        $patterns = $entry.AllowPatterns | ForEach-Object {
            "'$($_.Replace("\", "\\").Replace("'", "\'"))'"
        }
        ", allow_patterns=[$($patterns -join ', ')]"
    } else {
        ""
    }
    $python = "from huggingface_hub import snapshot_download; snapshot_download(repo_id='$repoLiteral', local_dir='/models/inference/$keyLiteral'$patternArgument)"
    docker compose run --rm --no-deps `
        --entrypoint python3 `
        vllm -c $python
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to download $($entry.Model)."
    }
}

Write-Host "Downloads complete. Inference files are visible under models\inference."
