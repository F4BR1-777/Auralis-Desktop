# Auralis: compilar nuevo Setup con el paquete offline de voz de la Fase 16.
# Ejecutar despues de completar APLICAR-FASE16.ps1.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$iss = Join-Path $kit 'Auralis-Fase-7\Auralis.iss'
$voice = Join-Path $kit 'Auralis-Portable\voice'
$exe = Join-Path $kit 'Auralis-Portable\auralis.exe'
if (!(Test-Path $iss)) { throw "No se encuentra Auralis.iss: $iss" }
if (!(Test-Path $exe)) { throw 'No se encuentra el exe portable compilado.' }
foreach ($name in @('piper.exe','es_AR-daniela-high.onnx','es_AR-daniela-high.onnx.json','LICENCIAS-VOZ.txt')) {
    if (!(Test-Path (Join-Path $voice $name))) { throw "Falta el archivo de voz: $name. Ejecuta antes APLICAR-FASE16.ps1" }
}
$content = [IO.File]::ReadAllText($iss, [Text.Encoding]::UTF8)
if (!$content.Contains('Auralis-Portable\voice\*')) { throw 'El script Inno Setup no incluye la carpeta de voz. Instala antes la Fase 16.' }
$iscc = @(
    (Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe')
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (!$iscc) {
    $cmd = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($cmd) { $iscc = $cmd.Source }
}
if (!$iscc) { throw 'No se encontro Inno Setup 6. Instala Inno Setup o abre el archivo Auralis.iss y pulsa Build > Compile.' }
& $iscc $iss
if ($LASTEXITCODE -ne 0) { throw "Inno Setup devolvio error $LASTEXITCODE" }
Write-Host 'Instalador creado con voz integrada. Revisa Auralis-Instalador.' -ForegroundColor Green
