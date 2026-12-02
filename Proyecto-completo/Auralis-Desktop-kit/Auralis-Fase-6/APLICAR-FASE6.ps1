# Auralis Fase 6 - aplica unicamente tres archivos; conserva las Fases 1-5.
# Revisa este script antes de ejecutarlo. No requiere administrador.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$project = Join-Path $root '..\fuente\BitChord-PC-Official-rust-2.0'
$portable = Join-Path $root '..\Auralis-Portable\auralis.exe'
$files = @('src\login.rs', 'src\backend.rs', 'src\ui\insights.rs')
if (!(Test-Path (Join-Path $project 'Cargo.toml'))) { throw 'Falta la carpeta fuente de Auralis.' }
if (!(Test-Path (Join-Path $project 'src\ui\nowplaying.rs'))) { throw 'Falta la fase de reproductor.' }
if (!(Test-Path $portable)) { throw 'Falta Auralis-Portable\auralis.exe; comprueba el proyecto.' }
foreach ($f in $files) {
    if (!(Test-Path (Join-Path $root $f)) -or !(Test-Path (Join-Path $project $f))) { throw "Falta $f" }
}
$backup = Join-Path (Split-Path -Parent $root) ('Respaldo-Fase6-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -ErrorAction Stop | Out-Null
foreach ($f in $files) {
    $dest = Join-Path $backup $f
    New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force -ErrorAction Stop | Out-Null
    Copy-Item -LiteralPath (Join-Path $project $f) -Destination $dest -ErrorAction Stop
}
Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis.exe') -ErrorAction Stop
$success = $false
try {
    foreach ($f in $files) {
        Copy-Item -LiteralPath (Join-Path $root $f) -Destination (Join-Path $project $f) -Force -ErrorAction Stop
    }
    Push-Location $project
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'Cargo no pudo compilar. El EXE anterior se conserva.' }
    } finally { Pop-Location }
    $built = Join-Path $project 'target\x86_64-pc-windows-msvc\release\auralis.exe'
    if (!(Test-Path $built) -or (Get-Item $built).Length -lt 100KB) { throw 'No se encontro un EXE valido.' }
    Copy-Item -LiteralPath $built -Destination $portable -Force -ErrorAction Stop
    $success = $true
    Write-Host "Fase 6 aplicada. EXE: $portable" -ForegroundColor Green
    Write-Host "Respaldo: $backup"
} finally {
    if (-not $success) {
        foreach ($f in $files) {
            Copy-Item -LiteralPath (Join-Path $backup $f) -Destination (Join-Path $project $f) -Force -ErrorAction Stop
        }
        Copy-Item -LiteralPath (Join-Path $backup 'auralis.exe') -Destination $portable -Force -ErrorAction Stop
        Write-Warning "Se restauro el codigo y el EXE anteriores desde: $backup"
    }
}
