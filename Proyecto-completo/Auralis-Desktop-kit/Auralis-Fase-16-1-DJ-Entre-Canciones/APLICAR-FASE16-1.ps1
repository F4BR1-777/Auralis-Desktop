# Auralis Fase 16.1 - Correccion del DJ: hablar solo ANTES de una nueva pista.
# Requiere haber instalado la Fase 16 (Piper). Windows PowerShell 5.1 compatible.
# Revisa el codigo de este archivo antes de ejecutarlo.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$src = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$ui = Join-Path $src 'src\ui'
$djPath = Join-Path $ui 'dj.rs'
$playbackPath = Join-Path $ui 'playback.rs'
$patchedDj = Join-Path $PSScriptRoot 'src-ui\dj.rs'
$built = Join-Path $src 'target\x86_64-pc-windows-msvc\release\auralis.exe'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)

foreach ($path in @($djPath, $playbackPath, $patchedDj)) {
    if (!(Test-Path -LiteralPath $path)) { throw "No se encontro: $path" }
}
if (Get-Process auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente desde el icono de la bandeja > Salir antes de continuar.'
}
if (!(Test-Path -LiteralPath (Join-Path $src 'Cargo.toml'))) { throw 'No se encontro Cargo.toml.' }
if (!(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $installed) 'voice\piper.exe')) -and
    !(Test-Path -LiteralPath (Join-Path (Split-Path -Parent $portable) 'voice\piper.exe'))) {
    throw 'No se encontro la voz Piper de la Fase 16. Instala primero la voz oficial.'
}

# No sobreescribir modificaciones desconocidas del DJ: este parche es exclusivamente Fase 16.
$expectedDj = 'd4d5b6bdbe7922061a1037bfc9318eec15531bf02b669428555f5180d6e022e0'
$gotDj = (Get-FileHash -LiteralPath $djPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($gotDj -ne $expectedDj) {
    throw "dj.rs no corresponde a la Fase 16 original ($gotDj). No se sobrescribio nada."
}

# Localizar solo el comienzo de play_current_at: no tocar funciones parecidas.
$playback = [IO.File]::ReadAllText($playbackPath, [Text.Encoding]::UTF8).Replace("`r`n", "`n")
$needle = @'
    pub(super) fn play_current_at(&mut self, at: Duration, report: bool) {
        let Some(track) = self.current().cloned() else { return };
'@
$insertion = @'
    pub(super) fn play_current_at(&mut self, at: Duration, report: bool) {
        let Some(track) = self.current().cloned() else { return };
        // Fase 16.1: el DJ anuncia ANTES de arrancar el audio de la nueva pista.
        // La voz en espera no cuenta segundos ni interrumpe una cancion ya sonando.
        if at.is_zero() {
            let mut dj = std::mem::take(&mut self.dj);
            let wait_for_voice = dj.before_track_start(self, &track, at, report);
            self.dj = dj;
            if wait_for_voice {
                // No hacer un crossfade anticipado durante una intervencion del DJ.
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
function Count-Exact([string]$haystack, [string]$needle) {
    return ([regex]::Matches($haystack, [regex]::Escape($needle))).Count
}
$matches = Count-Exact $playback $needle
if ($matches -ne 1) { throw "El inicio de play_current_at cambio ($matches coincidencias). No se modificara." }
if ($playback.Contains('dj.before_track_start(self, &track, at, report)')) {
    throw 'La Fase 16.1 parece ya estar aplicada en playback.rs.'
}

$backup = Join-Path $kit ('Respaldo-Fase16-1-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item -LiteralPath $djPath -Destination (Join-Path $backup 'dj.rs')
Copy-Item -LiteralPath $playbackPath -Destination (Join-Path $backup 'playback.rs')
if (Test-Path $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable-anterior.exe') }
if (Test-Path $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado-anterior.exe') }

try {
    [IO.File]::WriteAllText($playbackPath, $playback.Replace($needle, $insertion), $utf8)
    Copy-Item -LiteralPath $patchedDj -Destination $djPath -Force
    Write-Host 'Fase 16.1 aplicada a la fuente. Compilando Auralis...' -ForegroundColor Cyan
    Push-Location $src
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Cargo fallo con codigo $LASTEXITCODE" }
    } finally { Pop-Location }
    if (!(Test-Path -LiteralPath $built)) { throw 'El ejecutable no se genero.' }

    foreach ($dest in @($portable, $installed)) {
        $dir = Split-Path -Parent $dest
        if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $built -Destination $dest -Force
        Write-Host "Actualizado: $dest" -ForegroundColor Green
    }
    Write-Host "Fase 16.1 terminada. Respaldo: $backup" -ForegroundColor Green
    Write-Host 'La carpeta voice de Piper no se modifico.' -ForegroundColor Yellow
} catch {
    Write-Warning "Fallo la Fase 16.1: $($_.Exception.Message)"
    Copy-Item -LiteralPath (Join-Path $backup 'dj.rs') -Destination $djPath -Force
    Copy-Item -LiteralPath (Join-Path $backup 'playback.rs') -Destination $playbackPath -Force
    $oldPortable = Join-Path $backup 'auralis-portable-anterior.exe'
    $oldInstalled = Join-Path $backup 'auralis-instalado-anterior.exe'
    if (Test-Path $oldPortable) { Copy-Item -LiteralPath $oldPortable -Destination $portable -Force }
    if (Test-Path $oldInstalled) { Copy-Item -LiteralPath $oldInstalled -Destination $installed -Force }
    Write-Warning 'Se restauraron fuentes y ejecutables anteriores.'
    throw
}
