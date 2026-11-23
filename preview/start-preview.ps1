param(
    [int]$Port = 4173
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot

$python = Get-Command python -ErrorAction SilentlyContinue
if (-not $python) {
    Write-Error "Python is required to run the local static preview server."
    exit 1
}

$url = "http://127.0.0.1:$Port/preview/"
Write-Host "Starting local iOS UI preview server at $url"
Write-Host "Serving repository root: $RepoRoot"
Write-Host "Press Ctrl+C to stop the preview server."

Start-Job -ScriptBlock {
    param($TargetUrl)
    Start-Sleep -Milliseconds 800
    Start-Process $TargetUrl
} -ArgumentList $url | Out-Null

Push-Location $RepoRoot
try {
    & python -m http.server $Port --bind 127.0.0.1
} finally {
    Pop-Location
}
