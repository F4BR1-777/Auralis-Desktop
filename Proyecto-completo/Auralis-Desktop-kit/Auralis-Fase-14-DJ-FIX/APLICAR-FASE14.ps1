# Auralis Fase 14 - DJ local (Windows)
# Revisa este archivo antes de ejecutarlo. Solo modifica cuatro archivos Rust
# del proyecto original, crea respaldo y recompila si no hay errores.
$ErrorActionPreference = 'Stop'

$kit = Split-Path -Parent $PSScriptRoot
$src = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$ui = Join-Path $src 'src\ui'
$module = Join-Path $ui 'dj.rs'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$built = Join-Path $src 'target\x86_64-pc-windows-msvc\release\auralis.exe'

if (!(Test-Path (Join-Path $src 'Cargo.toml'))) { throw "No encuentro el codigo Rust de Auralis: $src" }
if (Get-Process auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis por completo desde el icono de la bandeja > Salir.'
}
if (Test-Path $module) {
    throw 'src\ui\dj.rs ya existe. El parche podria estar aplicado; no lo sobreescribire.'
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $kit "Respaldo-Auralis-DJ-$timestamp"
New-Item -ItemType Directory -Force -Path $backup | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)
$names = @('mod.rs', 'pages.rs', 'playback.rs')
foreach ($name in $names) {
    $original = Join-Path $ui $name
    if (!(Test-Path $original)) { throw "Falta $original" }
    Copy-Item -LiteralPath $original -Destination (Join-Path $backup $name)
}

function Read-Source([string]$name) {
    $path = Join-Path $ui $name
    return ([System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8) -replace "`r`n", "`n")
}
function Replace-Once([string]$source, [string]$old, [string]$new, [string]$label) {
    $count = ([regex]::Matches($source, [regex]::Escape($old))).Count
    if ($count -ne 1) { throw "El codigo cambio en '$label' ($count coincidencias). No se modificara esa parte." }
    return $source.Replace($old, $new)
}
function Write-Source([string]$name, [string]$content) {
    [System.IO.File]::WriteAllText((Join-Path $ui $name), $content, $utf8)
}

# Calcular TODOS los cambios en memoria primero: si alguna marca no coincide,
# no modificamos el proyecto.
try {
    $mod = Read-Source 'mod.rs'
    $mod = Replace-Once $mod 'mod discovery;' "mod discovery;`nmod dj;" 'registrar modulo DJ'
    $mod = Replace-Once $mod '    taste: discovery::Taste,' "    taste: discovery::Taste,`n    dj: dj::Dj," 'estado DJ'
    $mod = Replace-Once $mod '            taste: discovery::Taste::load(get("auralis_discover_taste")),' "            taste: discovery::Taste::load(get(`"auralis_discover_taste`")),`n            dj: dj::Dj::load(&get)," 'inicializar DJ'
    $mod = Replace-Once $mod '        self.taste.observe(heard.as_ref(), seconds, playing_now);' "        self.taste.observe(heard.as_ref(), seconds, playing_now);`n        // El DJ interviene opcionalmente despues de varias canciones escuchadas.`n        let mut dj = std::mem::take(&mut self.dj);`n        dj.tick(self, ctx);`n        self.dj = dj;" 'actualizacion del DJ'
    $mod = Replace-Once $mod '        storage.set_string("auralis_discover_taste", serde_json::to_string(&self.taste).unwrap_or_default());' "        storage.set_string(`"auralis_discover_taste`", serde_json::to_string(&self.taste).unwrap_or_default());`n        storage.set_string(`"auralis_dj_enabled`", b(self.dj.enabled));`n        storage.set_string(`"auralis_dj_voice`", b(self.dj.voice));" 'guardar preferencia DJ'

    $playback = Read-Source 'playback.rs'
    $playback = Replace-Once $playback "    pub(super) fn toggle(&mut self) {`n        if self.queue.index.is_none() {" "    pub(super) fn toggle(&mut self) {`n        // Una accion manual cancela la reanudacion automatica del DJ.`n        self.dj.cancel_auto_resume();`n        if self.queue.index.is_none() {" 'pausa manual prioritaria'

    $pages = Read-Source 'pages.rs'
    $pages = Replace-Once $pages "    settings_discover(app, ui);`n    settings_downloads(ui);" "    settings_discover(app, ui);`n    settings_auralis_dj(app, ui);`n    settings_downloads(ui);" 'mostrar ajustes DJ'

    $newSection = @'
/// Settings - Auralis DJ. Everything is opt-in and runs locally on this computer.
fn settings_auralis_dj(app: &mut App, ui: &mut Ui) {
    section_label(ui, "Auralis DJ - recomendaciones habladas", None);
    settings_card(ui, |ui| {
        setting_row(ui, "Activar Auralis DJ", Some("Tras escuchar tres canciones, el DJ presenta la siguiente y te sugiere una recomendacion. Se activa solo si tu lo eliges."), |ui| {
            toggle(ui, &mut app.dj.enabled, "Auralis DJ");
        });
        divider(ui);
        setting_row(ui, "Voz del DJ", Some("Usa la sintesis de voz instalada en Windows. No envia tu historial ni consume servicios de IA de pago."), |ui| {
            toggle(ui, &mut app.dj.voice, "Voz local");
        });
        divider(ui);
        setting_row(ui, "Presentar la cancion", Some("Prueba una presentacion de la pista actual. La musica se pausa mientras habla y despues continua."), |ui| {
            if pill(ui, "Probar DJ", None, false).clicked() {
                if let Some(track) = app.playing_track().cloned() {
                    let pick = super::dj::recommend(app);
                    let message = super::dj::narration(&track, pick.as_ref());
                    let playing = app.playing();
                    app.dj.recommendation = pick;
                    app.dj.message = message.clone();
                    if app.dj.voice {
                        app.dj.speak(&app.audio, track.id, message, playing, ui.ctx().clone());
                    } else {
                        app.toast("Auralis DJ: presentacion guardada como texto");
                    }
                } else {
                    app.toast("Reproduce una cancion antes de probar el DJ");
                }
            }
        });
        if !app.dj.message.is_empty() {
            divider(ui);
            ui.label(egui::RichText::new(app.dj.message.as_str()).color(theme::text_dim()));
        }
        if let Some(song) = app.dj.recommendation.clone() {
            divider(ui);
            let name = format!("Sugerencia: {} - {}", song.title, song.artist_line());
            setting_row(ui, &name, Some("Cancion real de Descubrir o de la cola; no se anade automaticamente."), |ui| {
                if pill(ui, "Anadir a cola", None, false).clicked() {
                    app.actions.push(Action::Enqueue(song));
                }
            });
        } else {
            divider(ui);
            setting_row(ui, "Mas recomendaciones", Some("Abre Descubrir para cargar nuevas canciones relacionadas con tus escuchas."), |ui| {
                if pill(ui, "Abrir Descubrir", None, false).clicked() {
                    app.actions.push(Action::Go(Page::New));
                }
            });
        }
    });
}

'@
    # Windows PowerShell 5.1 interpreta scripts UTF-8 sin BOM con la pagina de codigos ANSI.
    # Reconstruimos el simbolo del comentario desde su codigo Unicode, sin escribirlo
    # literalmente en la cadena PowerShell. El archivo Rust se lee como UTF-8 arriba.
    $settingsMarker = '/// Settings ' + [char]0x203A + ' Playback.'
    $pages = Replace-Once $pages $settingsMarker ($newSection + $settingsMarker) 'seccion DJ'

    Write-Source 'mod.rs' $mod
    Write-Source 'playback.rs' $playback
    Write-Source 'pages.rs' $pages
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'src-ui\dj.rs') -Destination $module
    Write-Host 'Fase 14 aplicada al codigo. Iniciando compilacion Rust...' -ForegroundColor Cyan
    Push-Location $src
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Rust no pudo compilar (salida: $LASTEXITCODE)." }
    } finally { Pop-Location }
    if (!(Test-Path $built)) { throw "No se genero $built" }

    # Respaldo de ejecutables ANTES de reemplazarlos.
    if (Test-Path $portable) { Copy-Item $portable (Join-Path $backup 'auralis-portable-anterior.exe') }
    if (Test-Path $installed) { Copy-Item $installed (Join-Path $backup 'auralis-instalado-anterior.exe') }
    $destinations = @($portable, $installed)
    foreach ($dest in $destinations) {
        $parent = Split-Path -Parent $dest
        if (!(Test-Path $parent)) { New-Item -ItemType Directory -Force $parent | Out-Null }
        Copy-Item -LiteralPath $built -Destination $dest -Force
        Write-Host "Actualizado: $dest" -ForegroundColor Green
    }
    Write-Host "Fase 14 completada. Respaldo: $backup" -ForegroundColor Green
    Write-Host 'Abre Auralis > Ajustes > Auralis DJ y activa el DJ. Desactivado por defecto.' -ForegroundColor Cyan
} catch {
    Write-Warning "No se pudo completar: $($_.Exception.Message)"
    Write-Warning 'Restaurando los archivos Rust originales desde el respaldo...'
    foreach ($name in $names) {
        $prior = Join-Path $backup $name
        if (Test-Path $prior) { Copy-Item -LiteralPath $prior -Destination (Join-Path $ui $name) -Force }
    }
    if (Test-Path $module) { Remove-Item -LiteralPath $module -Force }
    # Si la copia fallo a mitad de proceso, restaurar los binarios anteriores.
    $oldPortable = Join-Path $backup 'auralis-portable-anterior.exe'
    $oldInstalled = Join-Path $backup 'auralis-instalado-anterior.exe'
    if (Test-Path $oldPortable) { Copy-Item $oldPortable $portable -Force }
    if (Test-Path $oldInstalled) { Copy-Item $oldInstalled $installed -Force }
    throw
}
