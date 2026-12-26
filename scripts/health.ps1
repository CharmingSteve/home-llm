param(
    [string[]]$BaseUrl = @(
        "http://127.0.0.1:8000",
        "http://127.0.0.1:8001"
    )
)

$ErrorActionPreference = "Stop"

foreach ($url in $BaseUrl) {
    $headers = @{}
    if ($url -match ':8001(?:/|$)') {
        $apiKeyLine = Get-Content ".env" |
            Where-Object { $_ -match '^VLLM_CPU_API_KEY=' } |
            Select-Object -Last 1
        if (-not $apiKeyLine) {
            throw "VLLM_CPU_API_KEY is missing from .env."
        }
        $headers.Authorization = "Bearer $($apiKeyLine.Substring($apiKeyLine.IndexOf('=') + 1))"
    }

    $models = Invoke-RestMethod -Uri "$url/v1/models" -Headers $headers -TimeoutSec 10
    if ($models.data.Count -lt 1) {
        throw "The vLLM server at $url returned no models."
    }

    Write-Host "Healthy at $url"
    $models.data | Select-Object id, max_model_len, owned_by | Format-Table -AutoSize
}
