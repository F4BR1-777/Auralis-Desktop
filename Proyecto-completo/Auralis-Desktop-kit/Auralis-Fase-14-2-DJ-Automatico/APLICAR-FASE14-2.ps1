# Auralis Fase 14.2 - correccion del DJ automatico.
# Lee este script antes de ejecutarlo. NO descarga contenido ni toca los datos del usuario.
# Solo modifica src/ui/dj.rs, src/ui/pages.rs y los dos ejecutables tras compilar.
$ErrorActionPreference = 'Stop'

$kit = Split-Path -Parent $PSScriptRoot
$source = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$ui = Join-Path $source 'src\ui'
$pagesPath = Join-Path $ui 'pages.rs'
$djPath = Join-Path $ui 'dj.rs'
$newDjPath = Join-Path $PSScriptRoot 'src-ui\dj.rs'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$built = Join-Path $source 'target\x86_64-pc-windows-msvc\release\auralis.exe'

if (!(Test-Path (Join-Path $source 'Cargo.toml'))) { throw "No encuentro el proyecto de Auralis: $source" }
if (!(Test-Path $djPath)) { throw 'Primero instala la Fase 14.1. Falta src\ui\dj.rs.' }
if (!(Test-Path $pagesPath)) { throw 'No encuentro src\ui\pages.rs.' }
if (!(Test-Path $newDjPath)) { throw 'Falta el dj.rs corregido en el ZIP.' }
if (Get-Process auralis -ErrorAction SilentlyContinue) { throw 'Cierra Auralis desde la bandeja del sistema > Salir.' }

$backup = Join-Path $kit ('Respaldo-DJ-Automatico-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $backup | Out-Null
Copy-Item -LiteralPath $pagesPath -Destination (Join-Path $backup 'pages.rs')
Copy-Item -LiteralPath $djPath -Destination (Join-Path $backup 'dj.rs')
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Replace-Once([string]$source, [string]$old, [string]$new, [string]$name) {
    $count = ([regex]::Matches($source, [regex]::Escape($old))).Count
    if ($count -ne 1) { throw "El bloque '$name' cambio: $count coincidencias. Ningun archivo sera actualizado." }
    return $source.Replace($old, $new)
}

try {
    $pages = [System.IO.File]::ReadAllText($pagesPath, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
    $old = 'setting_row(ui, "Activar Auralis DJ", Some("Tras escuchar tres canciones, el DJ presenta la siguiente y te sugiere una recomendacion. Se activa solo si tu lo eliges.")'
    $new = 'setting_row(ui, "Activar Auralis DJ", Some("Cuenta canciones escuchadas por al menos 25 segundos reales. Tras la tercera, presenta automaticamente la siguiente pista.")'
    $pages = Replace-Once $pages $old $new 'texto activar DJ'

    $old = '        divider(ui);' + "`n" + '        setting_row(ui, "Presentar la cancion", Some("Prueba una presentacion de la pista actual. La musica se pausa mientras habla y despues continua."), |ui| {' 
    $new = (
        '        divider(ui);' + "`n" +
        '        if app.dj.enabled {' + "`n" +
        '            ui.label(egui::RichText::new(app.dj.progress()).color(theme::text_dim()));' + "`n" +
        '            ui.add_space(8.0);' + "`n" +
        '        }' + "`n" +
        '        setting_row(ui, "Presentar la cancion", Some("Prueba la voz del DJ ahora, sin esperar tres canciones. La musica se pausa y luego se reanuda."), |ui| {'
    )
    $pages = Replace-Once $pages $old $new 'progreso automatico y boton probar'
    $pages = Replace-Once $pages 'Cancion real de Descubrir o de la cola; no se anade automaticamente.' 'Cancion real de Descubrir, no de tu cola. Tu eliges si agregarla.' 'descripcion sugerencia'

    # Evita aplicarlo sobre un proyecto que carece del enganche original en logic().
    $mod = [System.IO.File]::ReadAllText((Join-Path $ui 'mod.rs'), [System.Text.Encoding]::UTF8)
    if (!$mod.Contains('dj.tick(self, ctx);')) { throw 'Falta el enganche de Fase 14 en mod.rs.' }

    [System.IO.File]::WriteAllText($pagesPath, $pages, $utf8)
    Copy-Item -LiteralPath $newDjPath -Destination $djPath -Force

    Write-Host 'Aplicados los cambios. Compilando Auralis...' -ForegroundColor Cyan
    Push-Location $source
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Fallo la compilacion Rust ($LASTEXITCODE)." }
    } finally { Pop-Location }
    if (!(Test-Path $built)) { throw "No encuentro el binario compilado: $built" }

    if (Test-Path $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable-anterior.exe') }
    if (Test-Path $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado-anterior.exe') }
    foreach ($dest in @($portable, $installed)) {
        $dir = Split-Path -Parent $dest
        if (!(Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        Copy-Item -LiteralPath $built -Destination $dest -Force
        Write-Host "Actualizado: $dest" -ForegroundColor Green
    }
    Write-Host "Fase 14.2 finalizada. Respaldo: $backup" -ForegroundColor Green
} catch {
    Write-Warning "Error: $($_.Exception.Message)"
    # Si el cambio de fuente o build falla, deja el codigo anterior tal cual.
    Copy-Item -LiteralPath (Join-Path $backup 'pages.rs') -Destination $pagesPath -Force
    Copy-Item -LiteralPath (Join-Path $backup 'dj.rs') -Destination $djPath -Force
    if (Test-Path (Join-Path $backup 'auralis-portable-anterior.exe')) { Copy-Item -LiteralPath (Join-Path $backup 'auralis-portable-anterior.exe') -Destination $portable -Force }
    if (Test-Path (Join-Path $backup 'auralis-instalado-anterior.exe')) { Copy-Item -LiteralPath (Join-Path $backup 'auralis-instalado-anterior.exe') -Destination $installed -Force }
    Write-Warning 'Restaurados los archivos anteriores.'
    throw
}
