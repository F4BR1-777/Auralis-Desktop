# Auralis Fase 18 FIX5 - idempotente y con proteccion de codigo DJ.
# Solo cambia el script APLICAR-FASE18.ps1; no elimina modelos ni modifica Rust por si mismo.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$phase = Join-Path $kit 'Auralis-Fase-18-DJ-Todo-Incluido'
$installer = Join-Path $phase 'APLICAR-FASE18.ps1'
$prepare = Join-Path $phase 'PREPARAR-COMPONENTES-FASE18.ps1'
$newInstaller = Join-Path $PSScriptRoot 'APLICAR-FASE18-COMPAT.ps1'
$dj = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0\src\ui\dj.rs'
$knownInstaller = '44acaf7f8d874622e061b33db8be42580edc3d45d03e35e651753600170277dd'
$fixedInstaller = '944efd2c984cdafa0af99b538f1d0f9556cffc272576e1dc0d4c121476084d2f'
$fase17 = '325b48fb49cb6ab956b47b6ff96d3b20b145b7402f58e31ce824b7bfd97261de'
$fase18 = '5c91b36dd949a0314aae9476fb3b0e35075327a99f9b882c8bb30f9504983ffc'
foreach ($p in @($installer,$prepare,$newInstaller,$dj)) {
    if (!(Test-Path -LiteralPath $p)) { throw "No se encontro $p" }
}
if (Get-Process -Name 'auralis' -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente desde la bandeja (Salir) antes de ejecutar.'
}
$sourceHash = (Get-FileHash -LiteralPath $dj -Algorithm SHA256).Hash.ToLowerInvariant()
if ($sourceHash -ne $fase17 -and $sourceHash -ne $fase18) {
    throw "Codigo DJ personalizado o desconocido: $sourceHash. No se sobrescribira."
}
$newHash = (Get-FileHash -LiteralPath $newInstaller -Algorithm SHA256).Hash.ToLowerInvariant()
if ($newHash -ne $fixedInstaller) { throw 'El script FIX5 no coincide con la version verificada. No se aplico.' }
$installedHash = (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash.ToLowerInvariant()
if ($installedHash -eq $fixedInstaller) {
    Write-Host 'La correccion FIX5 ya esta aplicada.' -ForegroundColor Green
} elseif ($installedHash -eq $knownInstaller) {
    $backup = Join-Path $kit ('Respaldo-APLICAR-FASE18-FIX5-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ps1')
    Copy-Item -LiteralPath $installer -Destination $backup -Force
    Copy-Item -LiteralPath $newInstaller -Destination $installer -Force
    Write-Host "Script corregido. Respaldo: $backup" -ForegroundColor Green
} else {
    throw "El instalador de Fase 18 ya fue modificado ($installedHash). No se reemplazara automaticamente."
}
Write-Host 'El modelo Qwen, llama.cpp y la voz Kokoro ya estan descargados; no se eliminara la cache.' -ForegroundColor Cyan
Write-Host 'Ejecutando Fase 18 con comprobacion segura de componentes ya aplicados...' -ForegroundColor Cyan
& $installer
if (!$?) { throw 'Fase 18 no termino correctamente.' }
Write-Host 'Fase 18 terminada: revisa Auralis DJ antes de publicar el instalador.' -ForegroundColor Green
