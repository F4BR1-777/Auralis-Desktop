# Auralis Fase 18 FIX 4 - Kokoro y PowerShell 5.1.
# Sherpa-onnx escribe informacion de diagnostico en stderr aun si funciona.
# Este parche comprueba el codigo de salida + cabecera RIFF/WAVE del audio.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$phase = Join-Path $kit 'Auralis-Fase-18-DJ-Todo-Incluido'
$prepare = Join-Path $phase 'PREPARAR-COMPONENTES-FASE18.ps1'
$apply = Join-Path $phase 'APLICAR-FASE18.ps1'
foreach ($required in @($prepare, $apply)) {
    if (!(Test-Path -LiteralPath $required)) {
        throw "No se encontro $required. Extrae este FIX al lado de Auralis-Fase-18-DJ-Todo-Incluido."
    }
}
if (Get-Process -Name auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis por completo (incluida la bandeja) antes de ejecutar este parche.'
}

$beginMarker = '# Validate TTS by actually synthesizing audio; do not release a silent DJ.'
$endMarker = '# Put identical, self-contained files in both distributables. Keep the Piper fallback.'
$fixedMarker = '# AURALIS FASE 18 FIX4: test Kokoro sin errores falsos de stderr'
$body = [IO.File]::ReadAllText($prepare, [Text.Encoding]::UTF8)
if ($body.Contains($fixedMarker)) {
    Write-Host 'La correccion FIX4 ya esta aplicada.' -ForegroundColor Green
} else {
    if (!$body.Contains('function Expand-Official-TarBz2')) {
        throw 'Falta el FIX anterior de 7-Zip en el preparador de Fase 18.'
    }
    $beginIndex = $body.IndexOf($beginMarker, [StringComparison]::Ordinal)
    $endIndex = $body.IndexOf($endMarker, [StringComparison]::Ordinal)
    if ($beginIndex -lt 0 -or $endIndex -le $beginIndex -or
        $body.IndexOf($beginMarker, $beginIndex + 1, [StringComparison]::Ordinal) -ge 0 -or
        $body.IndexOf($endMarker, $endIndex + 1, [StringComparison]::Ordinal) -ge 0) {
        throw 'El bloque de prueba de voz no coincide con la version esperada. No se cambio ningun archivo.'
    }
    $replacement = @'
# AURALIS FASE 18 FIX4: test Kokoro sin errores falsos de stderr
# Sherpa-onnx registra diagnosticos en stderr incluso en ejecuciones correctas.
# PowerShell 5.1 con ErrorActionPreference=Stop puede confundirlos con errores.
# No ocultamos fallos reales: se comprueba exit code y WAV, y se guarda el log.
$testAudio = Join-Path $cache 'Auralis-Prueba-voz.wav'
$voiceLog = Join-Path $cache 'Auralis-Kokoro-prueba-stderr.log'
$voiceStdout = Join-Path $cache 'Auralis-Kokoro-prueba-stdout.log'
if (Test-Path -LiteralPath $testAudio) { Remove-Item -LiteralPath $testAudio -Force }
$voiceExitCode = -1
$previousPreference = $ErrorActionPreference
try {
    # Solo en esta llamada. El resto del instalador sigue con Stop.
    $ErrorActionPreference = 'Continue'
    & (Join-Path $voice 'sherpa-onnx-offline-tts.exe') `
        '--print-args=false' `
        "--kokoro-model=$(Join-Path $voice 'model\model.int8.onnx')" `
        "--kokoro-voices=$(Join-Path $voice 'model\voices.bin')" `
        "--kokoro-tokens=$(Join-Path $voice 'model\tokens.txt')" `
        "--kokoro-data-dir=$(Join-Path $voice 'model\espeak-ng-data')" `
        "--kokoro-lexicon=$(Join-Path $voice 'model\lexicon-us-en.txt'),$(Join-Path $voice 'model\lexicon-zh.txt')" `
        '--kokoro-lang=es' '--num-threads=4' '--sid=28' `
        "--output-filename=$testAudio" 'Hola, soy Auralis DJ. Vamos con la siguiente cancion.' `
        1> $voiceStdout 2> $voiceLog
    $voiceExitCode = $LASTEXITCODE
} finally {
    $ErrorActionPreference = $previousPreference
}
$validWav = $false
if (Test-Path -LiteralPath $testAudio) {
    $info = Get-Item -LiteralPath $testAudio
    if ($info.Length -ge 5000) {
        $header = New-Object byte[] 12
        $stream = [IO.File]::OpenRead($testAudio)
        try { $read = $stream.Read($header, 0, 12) }
        finally { $stream.Dispose() }
        if ($read -eq 12) {
            $riff = [Text.Encoding]::ASCII.GetString($header, 0, 4)
            $wave = [Text.Encoding]::ASCII.GetString($header, 8, 4)
            $validWav = ($riff -eq 'RIFF' -and $wave -eq 'WAVE')
        }
    }
}
if ($voiceExitCode -ne 0 -or !$validWav) {
    $details = '(sin registro de stderr)'
    if (Test-Path -LiteralPath $voiceLog) {
        $details = ((Get-Content -LiteralPath $voiceLog -Tail 18) -join "`n").Trim()
    }
    throw "Kokoro no genero un WAV valido. Codigo de salida: $voiceExitCode. Log: $voiceLog`n$details"
}
Write-Host "Voz de Kokoro comprobada: $testAudio" -ForegroundColor Green
Write-Host "Log de diagnostico: $voiceLog" -ForegroundColor DarkGray

'@
    # Guardar respaldo antes de tocar el preparador.
    $backup = Join-Path $kit ('Respaldo-FASE18-Kokoro-FIX4-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ps1')
    Copy-Item -LiteralPath $prepare -Destination $backup -Force
    $updated = $body.Substring(0, $beginIndex) + $replacement + $body.Substring($endIndex)
    [IO.File]::WriteAllText($prepare, $updated, (New-Object System.Text.UTF8Encoding($true)))
    Write-Host "Preparador corregido. Respaldo: $backup" -ForegroundColor Green
}

# PRIMERO probar modelo/voz sin volver a compilar Rust (evita perder 5 minutos).
Write-Host 'Probando Kokoro y paquetes disponibles SIN recompilar Rust...' -ForegroundColor Cyan
& $prepare
if (!$?) { throw 'El preparador no termino correctamente.' }
Write-Host 'Preparacion completada. Ahora se reintentara Fase 18, incluida la compilacion.' -ForegroundColor Cyan
& $apply
if (!$?) { throw 'El instalador de Fase 18 devolvio un error.' }
