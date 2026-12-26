param(
    [string[]]$BaseUrl = @(
        "http://127.0.0.1:8000",
        "http://127.0.0.1:8001"
    )
)

$ErrorActionPreference = "Stop"

foreach ($url in $BaseUrl) {
    $models = Invoke-RestMethod -Uri "$url/v1/models" -TimeoutSec 10
    if ($models.data.Count -lt 1) {
        throw "The vLLM server at $url returned no models."
    }

    Write-Host "Healthy at $url"
    $models.data | Select-Object id, max_model_len, owned_by | Format-Table -AutoSize
}
