# Auralis Fase 15 - Modo DJ real: selecciona y reproduce musica automaticamente.
# Actualiza solo dj.rs y la seccion de ajustes en pages.rs.
# Requiere Fase 14.2 instalada. No descarga ningun EXE, no toca tus cuentas.
$ErrorActionPreference = 'Stop'

$kit = Split-Path -Parent $PSScriptRoot
$src = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$ui = Join-Path $src 'src\ui'
$pagesPath = Join-Path $ui 'pages.rs'
$djPath = Join-Path $ui 'dj.rs'
$patchDj = Join-Path $PSScriptRoot 'src-ui\dj.rs'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$built = Join-Path $src 'target\x86_64-pc-windows-msvc\release\auralis.exe'

if (!(Test-Path (Join-Path $src 'Cargo.toml'))) { throw 'No se encontro el proyecto de Rust de Auralis.' }
if (!(Test-Path $djPath) -or !(Test-Path $pagesPath)) { throw 'Debes tener instalada la Fase 14.2 antes de la Fase 15.' }
if (!(Test-Path $patchDj)) { throw 'No se encontro el dj.rs actualizado en este ZIP.' }
if (Get-Process auralis -ErrorAction SilentlyContinue) { throw 'Cierra Auralis completamente desde la bandeja > Salir.' }

$backup = Join-Path $kit ('Respaldo-DJ-Real-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item -LiteralPath $djPath -Destination (Join-Path $backup 'dj.rs')
Copy-Item -LiteralPath $pagesPath -Destination (Join-Path $backup 'pages.rs')
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Replace-Once([string]$content, [string]$find, [string]$replacement, [string]$label) {
    $count = ([regex]::Matches($content, [regex]::Escape($find))).Count
    if ($count -ne 1) { throw "No se encontro el bloque '$label' ($count coincidencias). No se aplicara el parche." }
    return $content.Replace($find, $replacement)
}

try {
    $oldDj = [System.IO.File]::ReadAllText($djPath, [System.Text.Encoding]::UTF8)
    if (!$oldDj.Contains('pub fn progress(&self) -> String') -or !$oldDj.Contains('const BETWEEN_INTROS: u8 = 3;')) {
        throw 'dj.rs no corresponde a la Fase 14.2. Verifica que este instalada.'
    }
    if ($oldDj.Contains('pub fn begin_session(&mut self)')) {
        throw 'Esta fase ya parece instalada; no la aplicaras dos veces.'
    }
    $pages = [System.IO.File]::ReadAllText($pagesPath, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
    $pages = Replace-Once $pages 'setting_row(ui, "Activar Auralis DJ", Some("Cuenta canciones escuchadas por al menos 25 segundos reales. Tras la tercera, presenta automaticamente la siguiente pista.")' 'setting_row(ui, "Activar Auralis DJ", Some("Controla las presentaciones habladas. Para que el DJ elija y reproduzca musica por ti, inicia una sesion DJ abajo.")' 'explicacion del DJ'
    $pages = Replace-Once $pages 'section_label(ui, "Auralis DJ - recomendaciones habladas", None);' 'section_label(ui, "Auralis DJ - emisora personal", None);' 'titulo del DJ'

    $trigger = '        setting_row(ui, "Presentar la cancion", Some("Prueba la voz del DJ ahora, sin esperar tres canciones. La musica se pausa y luego se reanuda."), |ui| {'
    $newRow = @'
        setting_row(ui, "Modo DJ automatico", Some("Crea una sesion musical personalizada. Auralis elige canciones de Descubrir, las reproduce y habla entre algunos bloques."), |ui| {
            if app.dj.session_mode {
                if pill(ui, "Finalizar DJ", None, false).clicked() {
                    app.dj.end_session();
                    app.toast("Modo DJ finalizado; la cancion actual continua");
                }
            } else if pill(ui, "Iniciar DJ", None, false).clicked() {
                app.dj.begin_session();
                app.toast("Auralis DJ: preparando tu seleccion musical");
            }
        });
        divider(ui);
'@
    $pages = Replace-Once $pages $trigger ($newRow.TrimEnd("`r", "`n") + "`n" + $trigger) 'boton Iniciar DJ'

    $oldRecommend = '        if let Some(song) = app.dj.recommendation.clone() {'
    $newRecommend = @'
        if app.dj.session_mode {
            divider(ui);
            ui.label(egui::RichText::new("Modo DJ: Auralis elige y reproduce las canciones. No necesitas agregarlas manualmente a la cola.").color(theme::text_dim()));
        } else if let Some(song) = app.dj.recommendation.clone() {
'@
    $pages = Replace-Once $pages $oldRecommend ($newRecommend.TrimEnd("`r", "`n")) 'ocultar botones manuales mientras el DJ reproduce'

    # Validacion del enganche de la Fase 14 en la app actual.
    $mod = [System.IO.File]::ReadAllText((Join-Path $ui 'mod.rs'), [System.Text.Encoding]::UTF8)
    if (!$mod.Contains('dj.tick(self, ctx);')) { throw 'Falta la integracion DJ de la Fase 14 en mod.rs.' }

    [System.IO.File]::WriteAllText($pagesPath, $pages, $utf8)
    Copy-Item -LiteralPath $patchDj -Destination $djPath -Force

    Write-Host 'Fase 15 aplicada al codigo. Compilando Auralis...' -ForegroundColor Cyan
    Push-Location $src
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Fallo la compilacion Rust (codigo $LASTEXITCODE)." }
    } finally { Pop-Location }
    if (!(Test-Path $built)) { throw "No se encontro el ejecutable compilado: $built" }

    if (Test-Path $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable-anterior.exe') }
    if (Test-Path $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado-anterior.exe') }
    foreach ($dest in @($portable, $installed)) {
        $dir = Split-Path -Parent $dest
        if (!(Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        Copy-Item -LiteralPath $built -Destination $dest -Force
        Write-Host "Actualizado: $dest" -ForegroundColor Green
    }
    Write-Host "Fase 15 finalizada. Respaldo: $backup" -ForegroundColor Green
    Write-Host 'Abre Auralis > Ajustes > Auralis DJ > Iniciar DJ para iniciar musica seleccionada automaticamente.' -ForegroundColor Cyan
} catch {
    Write-Warning "No se completo la Fase 15: $($_.Exception.Message)"
    Copy-Item -LiteralPath (Join-Path $backup 'pages.rs') -Destination $pagesPath -Force
    Copy-Item -LiteralPath (Join-Path $backup 'dj.rs') -Destination $djPath -Force
    if (Test-Path (Join-Path $backup 'auralis-portable-anterior.exe')) {
        Copy-Item -LiteralPath (Join-Path $backup 'auralis-portable-anterior.exe') -Destination $portable -Force
    }
    if (Test-Path (Join-Path $backup 'auralis-instalado-anterior.exe')) {
        Copy-Item -LiteralPath (Join-Path $backup 'auralis-instalado-anterior.exe') -Destination $installed -Force
    }
    Write-Warning 'Restaurados los archivos Rust y ejecutables anteriores disponibles.'
    throw
}
