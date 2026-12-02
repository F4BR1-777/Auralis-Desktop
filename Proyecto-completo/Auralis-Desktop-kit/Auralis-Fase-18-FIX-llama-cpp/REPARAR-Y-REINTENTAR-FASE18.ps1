# Auralis Fase 18 FIX: corrected official llama.cpp release search.
# Windows PowerShell 5.1. Only replaces the component preparation script.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$base = Join-Path $kit 'Auralis-Fase-18-DJ-Todo-Incluido'
$source = Join-Path $PSScriptRoot 'PREPARAR-COMPONENTES-FASE18.ps1'
$target = Join-Path $base 'PREPARAR-COMPONENTES-FASE18.ps1'
$main = Join-Path $base 'APLICAR-FASE18.ps1'
foreach ($path in @($source,$target,$main)) {
    if (!(Test-Path -LiteralPath $path)) { throw "No existe: $path. Extrae este FIX en la carpeta Auralis-Desktop-kit." }
}
if (Get-Process auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente desde la bandeja > Salir.'
}
$backup = Join-Path $kit ('Respaldo-Preparador-Fase18-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ps1')
Copy-Item -LiteralPath $target -Destination $backup -Force
Copy-Item -LiteralPath $source -Destination $target -Force
Write-Host "Script de descarga corregido. Respaldo: $backup" -ForegroundColor Green
Write-Host 'Reanudando Fase 18 completa. El instalador mantiene su propia restauracion de seguridad.' -ForegroundColor Cyan
& $main
