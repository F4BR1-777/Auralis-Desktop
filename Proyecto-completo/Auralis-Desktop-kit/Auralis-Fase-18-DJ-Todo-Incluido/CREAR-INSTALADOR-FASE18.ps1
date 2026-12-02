# Build ONE Inno Setup installer embedding all DLLs, models and voice.
# Run after APLICAR-FASE18.ps1. Windows 10/11 x64, Inno Setup 6 needed by the packager only.
$ErrorActionPreference='Stop'
$kit = Split-Path -Parent $PSScriptRoot
$source = Join-Path $kit 'Auralis-Fase-7\Auralis.iss'
$dest = Join-Path $PSScriptRoot 'Auralis-Fase18.iss'
$portable = Join-Path $kit 'Auralis-Portable'
foreach ($f in @('auralis.exe','ai\llama-cli.exe','ai\qwen2.5-1.5b-instruct-q4_k_m.gguf',
     'voice\kokoro\sherpa-onnx-offline-tts.exe','voice\kokoro\model\model.int8.onnx')) {
    if (!(Test-Path -LiteralPath (Join-Path $portable $f))) {
        throw "Falta el componente obligatorio: $f. Ejecuta APLICAR-FASE18.ps1 antes de crear el instalador."
    }
}
if (!(Test-Path -LiteralPath $source)) { throw "Falta el script base Inno Setup: $source" }
$utf8=New-Object System.Text.UTF8Encoding($false)
$iss=[IO.File]::ReadAllText($source,[Text.Encoding]::UTF8)
if (!$iss.Contains('[Files]')) { throw 'La plantilla Inno no tiene seccion [Files].' }
# Fase 16 may already have added the voice wildcard. Avoid duplicate entries.
$add = @()
if (!$iss.Contains('Auralis-Portable\voice\*')) {
    $add += 'Source: "..\Auralis-Portable\voice\*"; DestDir: "{app}\voice"; Flags: ignoreversion recursesubdirs createallsubdirs'
}
if (!$iss.Contains('Auralis-Portable\ai\*')) {
    $add += 'Source: "..\Auralis-Portable\ai\*"; DestDir: "{app}\ai"; Flags: ignoreversion recursesubdirs createallsubdirs'
}
if ($add.Count -gt 0) { $iss = $iss.Replace('[Files]',("[Files]`r`n" + ($add -join "`r`n"))) }
$iss = [regex]::Replace($iss, '(?m)^#define MyAppVersion "[^"]+"', '#define MyAppVersion "3.2.0"')
$iss = [regex]::Replace($iss, '(?m)^AppVerName=.*$', 'AppVerName=Auralis Desktop 3.2 - DJ Intelligence')
$iss = [regex]::Replace($iss, '(?m)^OutputBaseFilename=.*$', 'OutputBaseFilename=Auralis-Setup-3.2.0-IA-Incluida')
[IO.File]::WriteAllText($dest,$iss,$utf8)
# Source template uses assets in the same folder as the .iss script.
$baseFolder=Split-Path -Parent $source
foreach ($f in @('Auralis.ico','CREDITOS.txt')) {
    $in=Join-Path $baseFolder $f
    if (!(Test-Path -LiteralPath $in)) { throw "Falta $in, necesario para Inno Setup." }
    Copy-Item -LiteralPath $in -Destination (Join-Path $PSScriptRoot $f) -Force
}
$compiler = @(
   (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
   (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe')
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (!$compiler) { throw 'No se encontro Inno Setup 6 (ISCC.exe). Solo el desarrollador lo necesita.' }
Write-Host 'Compilando instalador completo con Qwen y Kokoro. Puede ocupar mas de 1 GB...' -ForegroundColor Cyan
& $compiler $dest
if ($LASTEXITCODE -ne 0) { throw "Inno Setup termino con error $LASTEXITCODE" }
Write-Host 'Revisa Auralis-Instalador\Auralis-Setup-3.2.0-IA-Incluida.exe' -ForegroundColor Green
Write-Host 'Antes de publicar: instala el SETUP en un Windows limpio y verifica voz, IA y reproduccion.' -ForegroundColor Yellow
