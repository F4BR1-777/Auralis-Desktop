# Auralis Fase 11 - lyric renderer frame pacing.
# Run after inspecting this script. PowerShell 5.1 compatible.
$ErrorActionPreference = 'Stop'

$kit = Split-Path -Parent $PSScriptRoot
$source = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$nowFile = Join-Path $source 'src\ui\nowplaying.rs'
$appFile = Join-Path $source 'src\ui\mod.rs'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$built = Join-Path $source 'target\x86_64-pc-windows-msvc\release\auralis.exe'

if (Get-Process -Name 'auralis' -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente desde el icono de la bandeja > Salir antes de actualizar.'
}
foreach ($file in @($nowFile, $appFile)) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Archivo no encontrado: $file" }
}
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) { throw 'Cargo no disponible en PowerShell.' }

# Exact anchors. No wholesale file replacement: preserves Fase 10.1 and Fase 12 changes.
$oldNow = @'
    if out.animating {
        ui.ctx().request_repaint();
    }
'@
$newNow = @'
    if out.animating {
        // Auralis Fase 11: do not request an unlimited stream of frames while
        // playback continues. Animate genuine word timing at about 30 FPS,
        // and line-only transitions at about 20 FPS.
        let frame_ms = if lyrics.sync == Sync::Word { 33 } else { 50 };
        ui.ctx().request_repaint_after(std::time::Duration::from_millis(frame_ms));
    }
'@
$oldApp = @'
        } else if self.np_open && playing && !self.mini.busy() {
            ctx.request_repaint_after(Duration::from_millis(33));
'@
$newApp = @'
        } else if self.np_open && playing && !self.mini.busy() {
            // Auralis Fase 11: do not overdraw line-only lyrics. Rich karaoke
            // requests its own 33ms frames from nowplaying::synced.
            let cadence = if self.np_tab == NpTab::Lyrics { 50 } else { 33 };
            ctx.request_repaint_after(Duration::from_millis(cadence));
'@

function Normalize-Newlines([string]$s) { return $s.Replace("`r`n", "`n") }
function Check-And-Replace([string]$text, [string]$before, [string]$after, [string]$file) {
    $matchCount = [regex]::Matches($text, [regex]::Escape($before)).Count
    if ($matchCount -ne 1) {
        if ($text.Contains('Auralis Fase 11:')) {
            throw "Este archivo ya parece actualizado por Fase 11: $file"
        }
        throw "No se encontro una unica seccion compatible en $file. No se ha modificado nada."
    }
    return $text.Replace($before, $after)
}

$nowOriginal = [System.IO.File]::ReadAllText($nowFile)
$appOriginal = [System.IO.File]::ReadAllText($appFile)
$nowN = Normalize-Newlines $nowOriginal
$appN = Normalize-Newlines $appOriginal
$nowFixed = Check-And-Replace $nowN $oldNow $newNow $nowFile
$appFixed = Check-And-Replace $appN $oldApp $newApp $appFile
# Preflight complete. Do not create backup or write until both anchors match.
$backup = Join-Path $kit ('Respaldo-Rendimiento-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $backup | Out-Null
Copy-Item -LiteralPath $nowFile -Destination (Join-Path $backup 'nowplaying.rs')
Copy-Item -LiteralPath $appFile -Destination (Join-Path $backup 'mod.rs')
if (Test-Path -LiteralPath $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'portable-auralis.exe') }
if (Test-Path -LiteralPath $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'instalado-auralis.exe') }

$encoding = New-Object System.Text.UTF8Encoding($false)
$nowNl = if ($nowOriginal.Contains("`r`n")) { "`r`n" } else { "`n" }
$appNl = if ($appOriginal.Contains("`r`n")) { "`r`n" } else { "`n" }
try {
    [System.IO.File]::WriteAllText($nowFile, $nowFixed.Replace("`n", $nowNl), $encoding)
    [System.IO.File]::WriteAllText($appFile, $appFixed.Replace("`n", $appNl), $encoding)
    Write-Host 'Fase 11 aplicada al codigo. Compilando para Windows x64...'
    Push-Location $source
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Cargo termino con error ($LASTEXITCODE)." }
    } finally { Pop-Location }
    if (-not (Test-Path -LiteralPath $built -PathType Leaf)) { throw "No se encontro ejecutable: $built" }
    if (Get-Process -Name 'auralis' -ErrorAction SilentlyContinue) {
        throw 'Auralis se abrio durante la compilacion. Cierralo por completo antes de copiar el ejecutable.'
    }
    if (-not (Test-Path -LiteralPath (Split-Path -Parent $portable))) { New-Item -ItemType Directory -Force -Path (Split-Path -Parent $portable) | Out-Null }
    Copy-Item -LiteralPath $built -Destination $portable -Force
    if (Test-Path -LiteralPath $installed) {
        Copy-Item -LiteralPath $built -Destination $installed -Force
        $same = (Get-FileHash -Algorithm SHA256 -LiteralPath $portable).Hash -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $installed).Hash
        if (-not $same) { throw 'Los archivos portable e instalado no coinciden despues de copiarlos.' }
    } else {
        Write-Warning "No se encontro copia instalada en $installed. Solo se actualizo la portable."
    }
    Write-Host ''
    Write-Host 'OK: Fase 11 compilada. Abre Auralis desde el escritorio.' -ForegroundColor Green
    Write-Host "Portable: $portable"
    Write-Host "Instalado: $installed"
    Write-Host "Respaldo: $backup"
    Write-Host 'Mide el consumo de GPU con la misma cancion, misma pantalla y modo Letras/Portada.'
} catch {
    # No failed build/partial copy should replace the original working app.
    Copy-Item -LiteralPath (Join-Path $backup 'nowplaying.rs') -Destination $nowFile -Force
    Copy-Item -LiteralPath (Join-Path $backup 'mod.rs') -Destination $appFile -Force
    if (Test-Path -LiteralPath (Join-Path $backup 'portable-auralis.exe')) {
        Copy-Item -LiteralPath (Join-Path $backup 'portable-auralis.exe') -Destination $portable -Force
    }
    if (Test-Path -LiteralPath (Join-Path $backup 'instalado-auralis.exe')) {
        Copy-Item -LiteralPath (Join-Path $backup 'instalado-auralis.exe') -Destination $installed -Force
    }
    Write-Warning "Se restauraron codigo y ejecutables desde $backup"
    throw
}
