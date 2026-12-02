# Auralis Fase 18 FIX: no capturar los mensajes de 7-Zip como una ruta.
# Compatible con Windows PowerShell 5.1. Solo modifica el preparador Fase 18.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$phase18 = Join-Path $kit 'Auralis-Fase-18-DJ-Todo-Incluido'
$target = Join-Path $phase18 'PREPARAR-COMPONENTES-FASE18.ps1'
$main = Join-Path $phase18 'APLICAR-FASE18.ps1'
foreach ($p in @($target,$main)) {
    if (!(Test-Path -LiteralPath $p)) { throw "No existe: $p. Extrae este FIX junto a la carpeta original de Fase 18." }
}
if (Get-Process auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente, incluyendo su icono de bandeja, antes de aplicar el parche.'
}
$utf8 = New-Object System.Text.UTF8Encoding($true)
$body = [IO.File]::ReadAllText($target, [Text.Encoding]::UTF8)
$cases = @(
    @{
        before="& `$bootstrap 'x' `$extra ('-o' + `$work) '-y'"
        after="& `$bootstrap 'x' `$extra ('-o' + `$work) '-y' | Out-Null"
    },
    @{
        before="& `$seven 'x' `$archive ('-o' + `$work) '-y'"
        after="& `$seven 'x' `$archive ('-o' + `$work) '-y' | Out-Null"
    },
    @{
        before="& `$seven 'x' `$tars[0].FullName ('-o' + `$destination) '-y'"
        after="& `$seven 'x' `$tars[0].FullName ('-o' + `$destination) '-y' | Out-Null"
    }
)
if (!$body.Contains('function Get-Portable-7za')) { throw 'No esta presente el parche anterior de 7-Zip. Instala primero el FIX bzip2.' }
# Verify every edit before changing the file; never apply partial changes.
foreach ($c in $cases) {
    $oldCount = ([regex]::Matches($body,[regex]::Escape($c.before))).Count
    $newCount = ([regex]::Matches($body,[regex]::Escape($c.after))).Count
    if (($oldCount -ne 1 -and $newCount -ne 1) -or $oldCount -gt 1 -or $newCount -gt 1) {
        throw "No se encontro un bloque unico del comando de 7-Zip; se conservaron tus archivos. Bloque: $($c.before)"
    }
}
$updated = $body
foreach ($c in $cases) {
    # Avoid doubling the filter when a fix is already installed.
    if (!$updated.Contains($c.after)) { $updated = $updated.Replace($c.before,$c.after) }
}
if ($updated -ne $body) {
    $backup = Join-Path $kit ('Respaldo-Preparador-Fase18-7Zip-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ps1')
    Copy-Item -LiteralPath $target -Destination $backup -Force
    [IO.File]::WriteAllText($target, $updated, $utf8)
    Write-Host "Correccion aplicada. Respaldo: $backup" -ForegroundColor Green
} else {
    Write-Host 'La correccion ya estaba instalada.' -ForegroundColor Green
}
Write-Host '7-Zip ya no devolvera mensajes que puedan confundirse con la ruta del ejecutable.' -ForegroundColor Green
Write-Host 'Reintentando Fase 18; la cache de descargas se conserva.' -ForegroundColor Cyan
& $main
if (!$?) { throw 'La Fase 18 devolvio un error. Consulta el mensaje anterior.' }
