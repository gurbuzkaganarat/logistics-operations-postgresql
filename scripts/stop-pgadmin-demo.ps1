param(
    [string]$PgBin = 'C:\Program Files\PostgreSQL\18\bin'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$dataDir = Join-Path $projectRoot '.local_pg'

if (-not (Test-Path -LiteralPath $dataDir)) {
    Write-Output 'Demo kümesi bulunamadı.'
    exit 0
}

& (Join-Path $PgBin 'pg_ctl.exe') -D $dataDir status *> $null
if ($LASTEXITCODE -eq 0) {
    & (Join-Path $PgBin 'pg_ctl.exe') -D $dataDir -w stop
    if ($LASTEXITCODE -ne 0) { throw 'Demo sunucusu durdurulamadı.' }
} else {
    Write-Output 'Demo sunucusu zaten kapalı.'
}
