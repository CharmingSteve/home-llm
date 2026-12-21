param(
    [string]$BaseUrl = "http://192.168.88.218:8000"
)

$ErrorActionPreference = "Stop"

$models = Invoke-RestMethod -Uri "$BaseUrl/v1/models" -TimeoutSec 10
if ($models.data.Count -lt 1) {
    throw "The vLLM server returned no models."
}

Write-Host "Healthy at $BaseUrl"
$models.data | Select-Object id, max_model_len, owned_by | Format-Table -AutoSize
