[CmdletBinding()]
param(
    [switch]$Staged
)

$ErrorActionPreference = "Stop"
$files = if ($Staged) {
    git diff --cached --name-only --diff-filter=ACMR
} else {
    git ls-files
}

$patterns = @(
    "hf_[A-Za-z0-9]{20,}",
    "sk-[A-Za-z0-9_-]{20,}",
    "HF_TOKEN\s*=\s*[A-Za-z0-9_]{20,}"
)

$failures = @()
foreach ($file in $files) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        continue
    }

    $content = Get-Content -LiteralPath $file -Raw -ErrorAction SilentlyContinue
    foreach ($pattern in $patterns) {
        if ($content -match $pattern) {
            $failures += "$file matches $pattern"
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Error ("Possible secrets found:`n" + ($failures -join "`n"))
    exit 1
}

Write-Host "Secret scan passed."
