param(
    [int]$Port = 8000
)

Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force -Path (Join-Path $PSScriptRoot "media") | Out-Null
Write-Host "Starting pftestserver backend (pftestserver_db) on http://0.0.0.0:$Port ..."
python manage.py runserver "0.0.0.0:$Port"
