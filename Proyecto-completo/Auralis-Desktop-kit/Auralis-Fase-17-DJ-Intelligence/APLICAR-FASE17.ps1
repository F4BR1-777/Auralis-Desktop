# Auralis Fase 17: comentarios musicales dinamicos con IA LOCAL (Ollama).
# Windows PowerShell 5.1, UTF-8 sin BOM. No instala Ollama ni envia datos a servidores externos.
# Acepta Fase 16 o Fase 16.1. Respeta los otros parches y el modelo de voz Piper.
# Revisar el contenido de este archivo antes de ejecutarlo.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$src = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$ui = Join-Path $src 'src\ui'
$djPath = Join-Path $ui 'dj.rs'
$playbackPath = Join-Path $ui 'playback.rs'
$pagesPath = Join-Path $ui 'pages.rs'
$modPath = Join-Path $ui 'mod.rs'
$patchDj = Join-Path $PSScriptRoot 'src-ui\dj.rs'
$built = Join-Path $src 'target\x86_64-pc-windows-msvc\release\auralis.exe'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-Source([string]$path) {
    return [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8).Replace("`r`n", "`n")
}
function Write-Source([string]$path, [string]$value) {
    [IO.File]::WriteAllText($path, $value, $utf8)
}
function Replace-Once([string]$content, [string]$needle, [string]$value, [string]$label) {
    $hits = ([regex]::Matches($content, [regex]::Escape($needle))).Count
    if ($hits -ne 1) { throw "No se encontro un bloque unico en $label ($hits coincidencias). No se modifico el proyecto." }
    return $content.Replace($needle, $value)
}

foreach ($file in @($djPath, $playbackPath, $pagesPath, $modPath, $patchDj)) {
    if (!(Test-Path -LiteralPath $file)) { throw "No se encontro: $file" }
}
if (!(Test-Path -LiteralPath (Join-Path $src 'Cargo.toml'))) { throw 'Falta Cargo.toml del proyecto.' }
if (Get-Process auralis -ErrorAction SilentlyContinue) { throw 'Cierra Auralis por completo desde la bandeja > Salir.' }
if (!(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $installed) 'voice\piper.exe')) -and
    !(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $portable) 'voice\piper.exe'))) {
    throw 'Falta el paquete Piper de Fase 16. Instala primero la voz oficial.'
}

# Solo reemplazar versiones del DJ verificadas. Una modificacion desconocida
# no debe perderse, incluso si la compilacion llegase a terminar.
$fase16Hash = 'd4d5b6bdbe7922061a1037bfc9318eec15531bf02b669428555f5180d6e022e0'
$fase161Hash = '7a10a13e71dd98554ec332ad297ec1f364fb55d0b640bad78b95a08935332adb'
$currentHash = (Get-FileHash -LiteralPath $djPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($currentHash -ne $fase16Hash -and $currentHash -ne $fase161Hash) {
    throw "dj.rs no corresponde a las Fases 16 / 16.1 oficiales ($currentHash). No se sobrescribio nada."
}

$mod = Read-Source $modPath
$pages = Read-Source $pagesPath
$playback = Read-Source $playbackPath
if (!$mod.Contains('dj.tick(self, ctx);') -or !$mod.Contains('storage.set_string("auralis_dj_voice", b(self.dj.voice));')) {
    throw 'La integracion existente de Auralis DJ en mod.rs no se encontro.'
}
if ($mod.Contains('auralis_dj_ai_enabled')) { throw 'Fase 17 parece estar aplicada. No se duplicaran cambios.' }
if ($pages.Contains('Comentarios con IA local')) { throw 'La seccion IA ya existe en Ajustes. No se duplicara.' }
if (!$pages.Contains('setting_row(ui, "Modo DJ automatico"')) {
    throw 'No se encontro el boton Modo DJ automatico en Ajustes.'
}
$alreadyHooked = $playback.Contains('dj.before_track_start(self, &track, at, report)')
if ($currentHash -eq $fase16Hash -and $alreadyHooked) {
    throw 'El DJ y playback.rs son de fases distintas. Revisa tu codigo antes de actualizar.'
}
if ($currentHash -eq $fase161Hash -and !$alreadyHooked) {
    throw 'Falta el enganche Fase 16.1 en playback.rs. No se modificara un proyecto inconsistente.'
}

# Si Fase 16.1 no fue instalada, agregarla en esta actualizacion.
if (!$alreadyHooked) {
    $needle = @'
    pub(super) fn play_current_at(&mut self, at: Duration, report: bool) {
        let Some(track) = self.current().cloned() else { return };
'@
    $insertion = @'
    pub(super) fn play_current_at(&mut self, at: Duration, report: bool) {
        let Some(track) = self.current().cloned() else { return };
        // Fase 16.1: el DJ habla ANTES de empezar a reproducir la pista.
        if at.is_zero() {
            let mut dj = std::mem::take(&mut self.dj);
            let wait_for_voice = dj.before_track_start(self, &track, at, report);
            self.dj = dj;
            if wait_for_voice {
                self.pending_mix = None;
                self.handoff = false;
                self.mix_from = None;
                self.audio.send(AudioCmd::Stop);
                self.buffering = false;
                self.seek_drag = None;
                return;
            }
        }
'@
    $playback = Replace-Once $playback $needle $insertion 'iniciar pista solo despues de hablar'
}

$mod = Replace-Once $mod 'storage.set_string("auralis_dj_voice", b(self.dj.voice));' (
    "storage.set_string(`"auralis_dj_voice`", b(self.dj.voice));`n        storage.set_string(`"auralis_dj_ai_enabled`", b(self.dj.ai_enabled));"
) 'persistencia IA local'

$uiRow = @'
        setting_row(ui, "Comentarios con IA local", Some("Usa Ollama en esta PC para generar comentarios originales segun artistas y escuchas. Si falta el modelo, mantiene las frases basicas sin bloquear la musica."), |ui| {
            toggle(ui, &mut app.dj.ai_enabled, "IA local de Auralis DJ");
        });
        divider(ui);
        ui.label(egui::RichText::new("IA local: Ollama + qwen2.5:1.5b (instalacion separada). La voz sigue siendo Piper.").color(theme::text_dim()));
        ui.add_space(8.0);
'@
$pages = Replace-Once $pages '        setting_row(ui, "Modo DJ automatico",' (
    $uiRow.TrimEnd("`r", "`n") + "`n        setting_row(ui, `"Modo DJ automatico`","
) 'configuracion IA local'

$backup = Join-Path $kit ('Respaldo-Fase17-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item -LiteralPath $djPath -Destination (Join-Path $backup 'dj.rs') -Force
Copy-Item -LiteralPath $playbackPath -Destination (Join-Path $backup 'playback.rs') -Force
Copy-Item -LiteralPath $pagesPath -Destination (Join-Path $backup 'pages.rs') -Force
Copy-Item -LiteralPath $modPath -Destination (Join-Path $backup 'mod.rs') -Force
if (Test-Path $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable-anterior.exe') -Force }
if (Test-Path $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado-anterior.exe') -Force }

try {
    Write-Source $playbackPath $playback
    Write-Source $pagesPath $pages
    Write-Source $modPath $mod
    Copy-Item -LiteralPath $patchDj -Destination $djPath -Force
    Write-Host 'Fase 17 aplicada. Compilando Auralis...' -ForegroundColor Cyan
    Push-Location $src
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Cargo no pudo compilar (codigo $LASTEXITCODE)." }
    } finally { Pop-Location }
    if (!(Test-Path -LiteralPath $built)) { throw 'El archivo ejecutable no se genero.' }
    foreach ($dest in @($portable, $installed)) {
        $dir = Split-Path -Parent $dest
        if (!(Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        Copy-Item -LiteralPath $built -Destination $dest -Force
        Write-Host "Actualizado: $dest" -ForegroundColor Green
    }
    Write-Host "Fase 17 terminada. Respaldo: $backup" -ForegroundColor Green
    Write-Host 'Para activar comentarios generativos instala Ollama y qwen2.5:1.5b; consulta LEEME.txt.' -ForegroundColor Yellow
    Write-Host 'Sin Ollama, Piper sigue hablando con los comentarios seguros existentes.' -ForegroundColor Yellow
} catch {
    Write-Warning "No se pudo completar la Fase 17: $($_.Exception.Message)"
    Copy-Item -LiteralPath (Join-Path $backup 'dj.rs') -Destination $djPath -Force
    Copy-Item -LiteralPath (Join-Path $backup 'playback.rs') -Destination $playbackPath -Force
    Copy-Item -LiteralPath (Join-Path $backup 'pages.rs') -Destination $pagesPath -Force
    Copy-Item -LiteralPath (Join-Path $backup 'mod.rs') -Destination $modPath -Force
    $oldPortable = Join-Path $backup 'auralis-portable-anterior.exe'
    $oldInstalled = Join-Path $backup 'auralis-instalado-anterior.exe'
    if (Test-Path $oldPortable) { Copy-Item -LiteralPath $oldPortable -Destination $portable -Force }
    if (Test-Path $oldInstalled) { Copy-Item -LiteralPath $oldInstalled -Destination $installed -Force }
    Write-Warning 'Los fuentes y ejecutables respaldados fueron restaurados.'
    throw
}
