param(
    [string]$Container = "grokbuild-proxy",
    [string]$OutputDir = (Join-Path (Split-Path $PSScriptRoot -Parent) "cpa-export")
)

$ErrorActionPreference = "Stop"

$raw = & docker exec $Container cat /app/data/credentials.json
if ($LASTEXITCODE -ne 0) {
    throw "Failed to read credentials.json from container $Container"
}

$document = $raw | ConvertFrom-Json
$credentials = @($document.credentials)
if ($credentials.Count -eq 0) {
    throw "No credentials found"
}

$resolvedOutput = [System.IO.Path]::GetFullPath($OutputDir)
[System.IO.Directory]::CreateDirectory($resolvedOutput) | Out-Null
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$written = 0

foreach ($credential in $credentials) {
    if (-not $credential.access_token -and -not $credential.refresh_token) {
        throw "Credential $($credential.id) has no usable token"
    }

    $expired = [string]$credential.expires_at
    if ($credential.expires_at -is [DateTime]) {
        $expired = $credential.expires_at.ToUniversalTime().ToString("o")
    }

    $cpa = [ordered]@{
        type          = "xai"
        email         = [string]$credential.email
        access_token  = [string]$credential.access_token
        refresh_token = [string]$credential.refresh_token
        expired       = $expired
        sub           = [string]$credential.user_id
        disabled      = -not [bool]$credential.enabled
    }

    if ($credential.proxy_mode -eq "url" -and $credential.proxy_url) {
        $cpa.proxy_url = [string]$credential.proxy_url
    }

    $safeID = ([string]$credential.id) -replace '[^A-Za-z0-9._-]', '_'
    if (-not $safeID) {
        $safeID = "credential"
    }
    $fileName = "xai-{0:D3}-{1}.json" -f ($written + 1), $safeID
    $target = Join-Path $resolvedOutput $fileName
    $json = $cpa | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText($target, $json + [Environment]::NewLine, $utf8NoBom)
    $written++
}

Write-Output "exported=$written"
Write-Output "output=$resolvedOutput"
