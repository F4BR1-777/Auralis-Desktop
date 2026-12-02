# Auralis Fase 18 - FIX6: adaptacion segura del evento de fin de cancion.
# Solo sustituye el instalador conocido de FIX5. No modifica Rust directamente.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$phase = Join-Path $kit 'Auralis-Fase-18-DJ-Todo-Incluido'
$installer = Join-Path $phase 'APLICAR-FASE18.ps1'
$fixedFile = Join-Path $PSScriptRoot 'APLICAR-FASE18-COMPAT-FIX6.ps1'
$expectedFix5 = '944efd2c984cdafa0af99b538f1d0f9556cffc272576e1dc0d4c121476084d2f'
$expectedFix6 = 'a1dadfcc25d52eba80987547870b28f737a41d89fb2f5fcf10e0cbfff398eb5c'
foreach ($p in @($installer,$fixedFile)) {
    if (!(Test-Path -LiteralPath $p)) { throw "Falta un archivo del parche: $p" }
}
if (Get-Process -Name 'auralis' -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis desde la bandeja (Salir) antes de ejecutar.'
}
$patchHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $fixedFile).Hash.ToLowerInvariant()
if ($patchHash -ne $expectedFix6) { throw 'El contenido del FIX6 no coincide con el paquete verificado.' }
$installedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $installer).Hash.ToLowerInvariant()
if ($installedHash -eq $expectedFix6) {
    Write-Host 'FIX6 ya estaba aplicado. No se repetira el reemplazo.' -ForegroundColor Green
} elseif ($installedHash -eq $expectedFix5) {
    $backup = Join-Path $kit ('Respaldo-APLICAR-FASE18-FIX6-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ps1')
    Copy-Item -LiteralPath $installer -Destination $backup -Force
    Copy-Item -LiteralPath $fixedFile -Destination $installer -Force
    Write-Host "Instalador reparado. Respaldo: $backup" -ForegroundColor Green
} else {
    throw "El instalador tiene modificaciones no reconocidas ($installedHash). No se reemplazara."
}
# The prior FIX4 already prepared the bundled models; keep caches intact.
Write-Host 'Se conservaran Qwen, llama.cpp y Kokoro; no se borrara la cache.' -ForegroundColor Cyan
Write-Host 'Comprobando y ejecutando el instalador reparado...' -ForegroundColor Cyan
Unblock-File -LiteralPath $installer
& $installer
if (!$?) { throw 'La instalacion no termino correctamente.' }
Write-Host 'Fase 18 terminada. Abre Auralis y comprueba la narracion.' -ForegroundColor Green
