# GeoArqueo Gestor - respaldo logico de los esquemas public y etl
# Ejecutar con la misma cuenta Windows que creo la credencial.
$ErrorActionPreference = 'Stop'
$root = 'D:\Arqueolab\Respaldos'
$bin = 'C:\Program Files\PostgreSQL\18\bin'
$cfg = Join-Path $root 'Configuraciones'
$dest = Join-Path $root 'BaseDatos'
$logs = Join-Path $root 'Logs'
New-Item -ItemType Directory -Force -Path $dest,$logs | Out-Null
$stamp = (Get-Date -Format 'yyyyMMdd_HHmmss') + '_' + [guid]::NewGuid().ToString('N').Substring(0,8)
$file = Join-Path $dest "geoarqueo_$stamp.dump"
$log = Join-Path $logs "backup_$stamp.log"
$exitCode = 1
$names = @('PGHOST','PGPORT','PGDATABASE','PGUSER','PGSSLMODE','PGSSLROOTCERT','PGPASSWORD','PGCLIENTENCODING')
$old = @{}
foreach ($n in $names) { $old[$n] = [Environment]::GetEnvironmentVariable($n,'Process') }
try {
    $settings = Get-Content (Join-Path $cfg 'postgres.json') -Raw | ConvertFrom-Json
    $cred = Import-Clixml (Join-Path $cfg 'postgres.credential.xml')
    $env:PGHOST = $settings.host
    $env:PGPORT = '5432'
    $env:PGDATABASE = 'postgres'
    $env:PGUSER = $cred.UserName
    $env:PGSSLMODE = 'verify-full'
    $env:PGSSLROOTCERT = Join-Path $cfg 'supabase-ca.crt'
    $env:PGCLIENTENCODING = 'UTF8'
    if (!(Test-Path $env:PGSSLROOTCERT)) { throw 'Falta certificado CA de Supabase.' }
    $env:PGPASSWORD = $cred.GetNetworkCredential().Password
    & (Join-Path $bin 'pg_dump.exe') --format=custom --schema=public --schema=etl --no-password --file="$file.partial" 2>> $log
    if ($LASTEXITCODE -ne 0) { throw 'pg_dump fallo.' }
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    & (Join-Path $bin 'pg_restore.exe') --list "$file.partial" > "$file.inventario.txt.partial" 2>> $log
    if ($LASTEXITCODE -ne 0) { throw 'pg_restore --list fallo.' }
    & (Join-Path $bin 'pg_restore.exe') --file=NUL "$file.partial" 2>> $log
    if ($LASTEXITCODE -ne 0) { throw 'Lectura del respaldo fallo.' }
    $hash = (Get-FileHash "$file.partial" -Algorithm SHA256).Hash
    "$hash  $([IO.Path]::GetFileName($file))" | Set-Content "$file.sha256.txt.partial" -Encoding ascii
    Move-Item "$file.inventario.txt.partial" "$file.inventario.txt"
    Move-Item "$file.sha256.txt.partial" "$file.sha256.txt"
    Move-Item "$file.partial" $file
    Add-Content $log "$(Get-Date -Format o) OK: $file"
    $exitCode = 0
} catch {
    Add-Content $log "$(Get-Date -Format o) ERROR: $($_.Exception.Message)"
    Write-Error $_ -ErrorAction Continue
} finally {
    foreach ($n in $names) { [Environment]::SetEnvironmentVariable($n,$old[$n],'Process') }
    Remove-Variable cred -ErrorAction SilentlyContinue
}
exit $exitCode
