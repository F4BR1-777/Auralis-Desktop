# Auralis Fase 18 FIX: empaquetado de la voz, sin instalar descompresores.
# Requiere haber descomprimido Auralis-Fase-18-DJ-Todo-Incluido junto a esta carpeta.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$base = Join-Path $kit 'Auralis-Fase-18-DJ-Todo-Incluido'
$source = Join-Path $PSScriptRoot 'PREPARAR-COMPONENTES-FASE18.ps1'
$target = Join-Path $base 'PREPARAR-COMPONENTES-FASE18.ps1'
$main = Join-Path $base 'APLICAR-FASE18.ps1'
foreach ($path in @($source,$target,$main)) {
    if (!(Test-Path -LiteralPath $path)) { throw "No existe: $path. Descomprime el ZIP en Auralis-Desktop-kit." }
}
if (Get-Process auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente desde la bandeja > Salir.'
}
$backup = Join-Path $kit ('Respaldo-Preparador-Fase18-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ps1')
Copy-Item -LiteralPath $target -Destination $backup -Force
Copy-Item -LiteralPath $source -Destination $target -Force
Write-Host "Instalador reparado. Script anterior: $backup" -ForegroundColor Green
Write-Host 'Reiniciando Fase 18. Rust y EXEs tendran respaldo de seguridad.' -ForegroundColor Cyan
& $main
