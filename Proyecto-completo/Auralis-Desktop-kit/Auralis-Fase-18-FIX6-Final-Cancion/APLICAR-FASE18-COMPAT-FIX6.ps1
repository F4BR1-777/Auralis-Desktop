# Auralis Fase 18: unified offline DJ. PowerShell 5.1.
# Always review this script. It will back up source and EXEs before changes.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$src = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$ui = Join-Path $src 'src\ui'
$djPath = Join-Path $ui 'dj.rs'
$pagesPath = Join-Path $ui 'pages.rs'
$responsesPath = Join-Path $ui 'responses.rs'
$playbackPath = Join-Path $ui 'playback.rs'
$modPath = Join-Path $ui 'mod.rs'
$patch = Join-Path $PSScriptRoot 'src-ui\dj.rs'
$built = Join-Path $src 'target\x86_64-pc-windows-msvc\release\auralis.exe'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Text([string]$p) { return [IO.File]::ReadAllText($p,[Text.Encoding]::UTF8).Replace("`r`n","`n") }
function Write-Text([string]$p,[string]$s) { [IO.File]::WriteAllText($p,$s,$utf8) }
function Replace-Once([string]$s,[string]$old,[string]$new,[string]$label) {
    $n = ([regex]::Matches($s,[regex]::Escape($old))).Count
    if ($n -ne 1) { throw "No se encontro bloque unico ($label), coincidencias: $n. No se aplicaran cambios parciales." }
    return $s.Replace($old,$new)
}
foreach ($p in @($djPath,$pagesPath,$responsesPath,$modPath,$playbackPath,$patch)) {
    if (!(Test-Path -LiteralPath $p)) { throw "No existe $p" }
}
if (Get-Process auralis -ErrorAction SilentlyContinue) { throw 'Cierra Auralis completamente desde la bandeja > Salir.' }

# FASE18 FIX5: Official Fase17 AND official Fase18 source are supported.
# Never accept an unknown dj.rs: that would risk erasing the user's work.
$expected = '325b48fb49cb6ab956b47b6ff96d3b20b145b7402f58e31ce824b7bfd97261de'
$targetDJ = '5c91b36dd949a0314aae9476fb3b0e35075327a99f9b882c8bb30f9504983ffc'
$actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $djPath).Hash.ToLowerInvariant()
if ($actual -ne $expected -and $actual -ne $targetDJ) {
    throw "dj.rs no coincide con Fase 17 ni Fase 18 oficiales ($actual). Se conserva el trabajo existente."
}
if ($actual -eq $targetDJ) {
    Write-Host 'DJ de Fase 18 ya presente. Revisando solo los enganches restantes...' -ForegroundColor Cyan
}
$pages = Read-Text $pagesPath
$responses = Read-Text $responsesPath
$mod = Read-Text $modPath
$playback = Read-Text $playbackPath
if (!$mod.Contains('auralis_dj_ai_enabled') -or !$mod.Contains('dj.tick(self, ctx);')) { throw 'Falta la integracion de Fase 17 en mod.rs.' }
if (!$playback.Contains('dj.before_track_start(self, &track, at, report)')) { throw 'Falta el enganche Fase 16.1 para hablar ANTES de las canciones.' }
if (!$pages.Contains('Comentarios con IA local') -or !$pages.Contains('Modo DJ automatico')) { throw 'Falta la interfaz de DJ Fase 17.' }

# FIX6: count only an actual Finished event, before the match arms.
# This is independent of formatting or branching inside the Finished arms.
# It does not count manual skips, repeat-one, or Jam-managed transitions.
$callback = 'self.dj.note_completed();'
$callbackCount = ([regex]::Matches($responses,[regex]::Escape($callback))).Count
if ($callbackCount -gt 1) { throw 'Se encontraron varios contadores DJ. No se aplicaran cambios.' }
if ($callbackCount -eq 1) {
    if ($responses.Contains('if let AudioEvent::Finished { generation } = &ev {') -or
        $responses.Contains('if self.queue.repeat != Repeat::One { self.dj.note_completed(); }')) {
        Write-Host 'Evento de fin natural de cancion ya configurado; sin duplicados.' -ForegroundColor DarkGray
    } else {
        throw 'Existe un contador DJ con una integracion diferente. No se cambiara automaticamente.'
    }
} else {
    # Anchor on the single audio event loop; do NOT depend on the exact contents
    # or indentation of AudioEvent::Finished's individual match arms.
    $eventLoopPattern = '(?m)^(?<outer>[ \t]*)while[ \t]+let[ \t]+Ok\(ev\)[ \t]*=[ \t]*self\.ch\.audio_rx\.try_recv\(\)[ \t]*\{[ \t]*\n(?<inner>[ \t]*)match[ \t]+ev[ \t]*\{'
    $matches = [regex]::Matches($responses,$eventLoopPattern)
    if ($matches.Count -ne 1) {
        throw "No se encontro un bucle unico de eventos de audio ($($matches.Count)). No se hizo ningun cambio. Usa DIAGNOSTICO-FIX6.ps1."
    }
    $m = $matches[0]
    $outer = $m.Groups['outer'].Value
    $inner = $m.Groups['inner'].Value
    $injected = @(
        ($outer + 'while let Ok(ev) = self.ch.audio_rx.try_recv() {'),
        ($inner + 'if let AudioEvent::Finished { generation } = &ev {'),
        ($inner + '    if *generation == self.generation'),
        ($inner + '        && !self.jam.follows()'),
        ($inner + '        && self.queue.repeat != Repeat::One'),
        ($inner + '    {'),
        ($inner + '        self.dj.note_completed();'),
        ($inner + '    }'),
        ($inner + '}'),
        ($inner + 'match ev {')
    ) -join "`n"
    $responses = $responses.Substring(0,$m.Index) + $injected + $responses.Substring($m.Index + $m.Length)
    Write-Host 'FIX6: evento de cancion terminada integrado sin tocar las ramas de audio.' -ForegroundColor Cyan
}

# Avoid misleading 'Ollama installed separately' setting. Do not expose counters.
$old = 'ui.label(egui::RichText::new("IA local: Ollama + qwen2.5:1.5b (instalacion separada). La voz sigue siendo Piper.").color(theme::text_dim()));'
$new = 'ui.label(egui::RichText::new("IA Qwen y voz Kokoro incluidas en Auralis: sin Ollama, claves ni instalaciones separadas.").color(theme::text_dim()));'
if ($pages.Contains($new)) {
    if (([regex]::Matches($pages,[regex]::Escape($new))).Count -ne 1) {
        throw 'Se encontraron etiquetas de IA integrada duplicadas.'
    }
    Write-Host 'Etiqueta de IA incluida: ya aplicada.' -ForegroundColor DarkGray
} else {
    $pages = Replace-Once $pages $old $new 'texto IA integrada'
} 
$pattern = 'setting_row\(ui, "Voz del DJ", Some\("[^"\r\n]*"\)'
if (([regex]::Matches($pages,$pattern)).Count -ne 1) { throw 'La configuracion Voz del DJ ya cambio; no se editara de forma insegura.' }
$pages = [regex]::Replace($pages,$pattern,'setting_row(ui, "Voz del DJ", Some("Voz oficial Auralis: Kokoro (espanol) offline, incluida en el instalador. No usa voces de Windows.")',1)
$pattern = 'setting_row\(ui, "Comentarios con IA local", Some\("[^"\r\n]*"\)'
if (([regex]::Matches($pages,$pattern)).Count -ne 1) { throw 'La configuracion IA local ya cambio; no se modificara.' }
$pages = [regex]::Replace($pages,$pattern,'setting_row(ui, "Comentarios con IA local", Some("Qwen redacta comentarios musicales usando tus gustos locales. El modelo va incluido; si tarda, usa un comentario de respaldo.")',1)
if ($pages.Contains('app.dj.progress()')) { throw 'Existe otro contador visible desconocido. No se modificara.' }

$backup = Join-Path $kit ('Respaldo-Fase18-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
foreach ($item in @($djPath,$pagesPath,$responsesPath)) { Copy-Item -LiteralPath $item -Destination (Join-Path $backup (Split-Path -Leaf $item)) -Force }
if (Test-Path $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable.exe') -Force }
if (Test-Path $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado.exe') -Force }
try {
    Write-Text $responsesPath $responses
    Write-Text $pagesPath $pages
    if ($actual -ne $targetDJ) {
        Copy-Item -LiteralPath $patch -Destination $djPath -Force
    }
    Push-Location $src
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Cargo fallo con codigo $LASTEXITCODE." }
    } finally { Pop-Location }
    if (!(Test-Path -LiteralPath $built)) { throw 'Cargo no genero el ejecutable.' }
    foreach ($dest in @($portable,$installed)) {
        if (!(Test-Path (Split-Path -Parent $dest))) { throw "No existe la carpeta: $dest" }
        Copy-Item -LiteralPath $built -Destination $dest -Force
        Write-Host "Actualizado: $dest" -ForegroundColor Green
    }
    Write-Host 'Preparando IA y voz autocontenidas (descargas SOLO para el creador del instalador)...' -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot 'PREPARAR-COMPONENTES-FASE18.ps1')
    if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw 'No se pudo empaquetar IA/voz.' }
    Write-Host "Fase 18 aplicada. Respaldo: $backup" -ForegroundColor Green
    Write-Host 'Para distribuir todo en un unico instalador ejecuta CREAR-INSTALADOR-FASE18.ps1' -ForegroundColor Cyan
} catch {
    Write-Warning "Fase 18 interrumpida: $($_.Exception.Message)"
    foreach ($item in @($djPath,$pagesPath,$responsesPath)) {
        $old = Join-Path $backup (Split-Path -Leaf $item)
        if (Test-Path $old) { Copy-Item -LiteralPath $old -Destination $item -Force }
    }
    foreach ($p in @(@($portable,'auralis-portable.exe'),@($installed,'auralis-instalado.exe'))) {
        $old = Join-Path $backup $p[1]
        if (Test-Path $old) { Copy-Item -LiteralPath $old -Destination $p[0] -Force }
    }
    Write-Warning 'Archivos Rust y ejecutables recuperados. Modelos descargados se conservan en la cache.'
    throw
}
