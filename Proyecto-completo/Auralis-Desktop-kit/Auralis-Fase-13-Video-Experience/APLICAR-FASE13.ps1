# Auralis Fase 13 - Video Experience (Windows)
# Review this script before execution; updates main.rs, ui/mod.rs, ui/nowplaying.rs and adds video.rs.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$source = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$built = Join-Path $source 'target\x86_64-pc-windows-msvc\release\auralis.exe'
$manifest = Join-Path $PSScriptRoot 'cambios.json'
$videoRs = Join-Path $PSScriptRoot 'video.rs'
$destVideo = Join-Path $source 'src\video.rs'

if (Get-Process auralis -ErrorAction SilentlyContinue) { throw 'Cierra Auralis por completo desde la bandeja > Salir.' }
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) { throw 'Rust/Cargo no disponible en PowerShell.' }
foreach ($p in @($manifest, $videoRs, $portable, (Join-Path $source 'Cargo.toml'))) {
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw "Falta: $p" }
}
if (Test-Path -LiteralPath $destVideo) { throw 'La Fase 13 ya parece instalada: src\video.rs existe.' }

$changes = (Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json).changes
$updated = @{}
foreach ($c in $changes) {
    $path = Join-Path $source ([string]$c.file)
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Falta archivo: $path" }
    if (-not $updated.ContainsKey($path)) {
        $updated[$path] = [System.IO.File]::ReadAllText($path).Replace("`r`n", "`n")
    }
    $src = [string]$updated[$path]
    $old = [string]$c.old
    $new = [string]$c.new
    $count = [regex]::Matches($src, [regex]::Escape($old)).Count
    if ($count -ne 1) { throw "Parche incompatible o repetido: $($c.label). No se modifico nada." }
    $updated[$path] = $src.Replace($old, $new)
}

$backup = Join-Path $kit ('Respaldo-Fase13-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
foreach ($path in $updated.Keys) {
    $relative = $path.Substring($source.Length).TrimStart('\')
    $backupPath = Join-Path $backup $relative
    New-Item -ItemType Directory -Path (Split-Path -Parent $backupPath) -Force | Out-Null
    Copy-Item -LiteralPath $path -Destination $backupPath
}
Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable.exe')
$installedExists = Test-Path -LiteralPath $installed -PathType Leaf
if ($installedExists) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-installed.exe') }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$ok = $false
try {
    foreach ($path in $updated.Keys) { [System.IO.File]::WriteAllText($path, [string]$updated[$path], $utf8) }
    Copy-Item -LiteralPath $videoRs -Destination $destVideo -Force
    Push-Location $source
    try {
        & cargo test --locked --target x86_64-pc-windows-msvc only_youtube_video_ids
        if ($LASTEXITCODE -ne 0) { throw 'La prueba de validacion de video fallo.' }
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'La compilacion Rust fallo. Se restauraran las fuentes.' }
    } finally { Pop-Location }
    if (-not (Test-Path -LiteralPath $built -PathType Leaf)) { throw 'La compilacion no genero auralis.exe.' }
    Copy-Item -LiteralPath $built -Destination $portable -Force
    if ($installedExists) { Copy-Item -LiteralPath $built -Destination $installed -Force }
    $ok = $true
} finally {
    if (-not $ok) {
        foreach ($path in $updated.Keys) {
            $relative = $path.Substring($source.Length).TrimStart('\')
            Copy-Item -LiteralPath (Join-Path $backup $relative) -Destination $path -Force
        }
        if (Test-Path -LiteralPath $destVideo) { Remove-Item -LiteralPath $destVideo -Force }
        if (Test-Path -LiteralPath (Join-Path $backup 'auralis-portable.exe')) { Copy-Item -LiteralPath (Join-Path $backup 'auralis-portable.exe') -Destination $portable -Force }
        if ($installedExists) { Copy-Item -LiteralPath (Join-Path $backup 'auralis-installed.exe') -Destination $installed -Force }
        Write-Warning 'No se completo la Fase 13. Se restauraron los archivos anteriores.'
    }
}
Write-Host 'Fase 13 completada: Video Experience (reproductor web oficial en ventana separada).' -ForegroundColor Green
Write-Host "Respaldo: $backup"
Write-Host "Portable: $portable"
Write-Host "Instalado: $installed"
