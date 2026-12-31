param(
    [string]$PgBin = 'C:\Program Files\PostgreSQL\18\bin'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$dataDir = Join-Path $projectRoot '.local_pg'
$logPath = Join-Path $projectRoot '.local_pg.log'
$port = 55443
$database = 'portfolio_logistics_demo'
$dbUser = 'portfolio'

foreach ($program in @('initdb.exe', 'pg_ctl.exe', 'psql.exe')) {
    if (-not (Test-Path -LiteralPath (Join-Path $PgBin $program))) {
        throw "PostgreSQL programı bulunamadı: $program. -PgBin ile bin klasörünü verin."
    }
}

if (-not (Test-Path -LiteralPath $dataDir)) {
    & (Join-Path $PgBin 'initdb.exe') -D $dataDir -U $dbUser -A trust -E UTF8 --locale=C --no-instructions
    if ($LASTEXITCODE -ne 0) { throw 'Demo veritabanı kümesi oluşturulamadı.' }
}

& (Join-Path $PgBin 'pg_ctl.exe') -D $dataDir status *> $null
if ($LASTEXITCODE -ne 0) {
    & (Join-Path $PgBin 'pg_ctl.exe') -D $dataDir -l $logPath -o "-p $port -h 127.0.0.1" -w start
    if ($LASTEXITCODE -ne 0) { throw 'Demo PostgreSQL sunucusu başlatılamadı.' }
}

$psql = Join-Path $PgBin 'psql.exe'
$connectionArgs = @('-h', '127.0.0.1', '-p', "$port", '-U', $dbUser, '-v', 'ON_ERROR_STOP=1')
$exists = & $psql @connectionArgs -d postgres -At -c "SELECT 1 FROM pg_database WHERE datname = '$database'"
if ($LASTEXITCODE -ne 0) { throw 'Demo sunucusuna bağlanılamadı.' }

if ($exists -ne '1') {
    & $psql @connectionArgs -d postgres -c "CREATE DATABASE $database"
    if ($LASTEXITCODE -ne 0) { throw 'Demo veritabanı oluşturulamadı.' }

    foreach ($relativeFile in @(
        'sql\001_schema.sql',
        'sql\002_operations.sql',
        'sql\003_seed.sql',
        'sql\003_scenarios.sql',
        'sql\004_reports.sql'
    )) {
        $sqlFile = Join-Path $projectRoot $relativeFile
        Write-Output "Yükleniyor: $relativeFile"
        & $psql @connectionArgs -d $database -q -f $sqlFile
        if ($LASTEXITCODE -ne 0) { throw "SQL yüklemesi başarısız: $relativeFile" }
    }
} else {
    Write-Output 'Demo veritabanı zaten var; mevcut veriler korunuyor.'

    $scenarioExists = & $psql @connectionArgs -d $database -At -c 'SELECT 1 FROM orders WHERE order_id = 1009'
    if ($LASTEXITCODE -ne 0) { throw 'Demo senaryo durumu okunamadı.' }
    if ($scenarioExists -ne '1') {
        Write-Output 'Ek sentetik senaryolar yükleniyor.'
        & $psql @connectionArgs -d $database -q -f (Join-Path $projectRoot 'sql\003_scenarios.sql')
        if ($LASTEXITCODE -ne 0) { throw 'Ek senaryolar yüklenemedi.' }
    }
}

& $psql @connectionArgs -d $database -q -f (Join-Path $projectRoot 'tests\001_checks.sql')
if ($LASTEXITCODE -ne 0) { throw 'Demo iş kuralı denetimleri başarısız.' }

Write-Output ''
Write-Output 'pgAdmin bağlantısı hazır:'
Write-Output '  Host: 127.0.0.1'
Write-Output "  Port: $port"
Write-Output '  Kullanıcı: portfolio'
Write-Output "  Veritabanı: $database"
Write-Output '  Parola: yok (yalnızca bu yerel demo kümesinde trust)'
Write-Output 'Query Tool içinde demo.sql ve queries.sql dosyalarını çalıştırın.'
