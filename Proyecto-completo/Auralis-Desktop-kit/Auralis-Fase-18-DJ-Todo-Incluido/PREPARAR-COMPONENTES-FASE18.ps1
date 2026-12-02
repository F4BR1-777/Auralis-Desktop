# Auralis Fase 18. Developer-only bundling: downloads trusted releases ONCE.
# End users receive the AI and voice INSIDE Auralis-Setup; no other install needed.
# Windows PowerShell 5.1 compatible; inspect before running.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$kit = Split-Path -Parent $PSScriptRoot
$cache = Join-Path $kit 'Auralis-Cache-FASE18'
$stage = Join-Path $kit 'Auralis-Modelos-FASE18'
$ai = Join-Path $stage 'ai'
$voice = Join-Path $stage 'voice\kokoro'
New-Item -ItemType Directory -Force -Path @($cache, $ai, $voice) | Out-Null

function Download-Once([string]$url, [string]$dest, [long]$minBytes) {
    if ((Test-Path -LiteralPath $dest) -and (Get-Item -LiteralPath $dest).Length -ge $minBytes) { return }
    $partial = $dest + '.partial'
    if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Force }
    Write-Host ('Descargando ' + [IO.Path]::GetFileName($dest)) -ForegroundColor Cyan
    $web = New-Object System.Net.WebClient
    $web.Headers.Add('User-Agent', 'Auralis-Desktop-Packager/18')
    try { $web.DownloadFile($url, $partial) } finally { $web.Dispose() }
    if ((Get-Item $partial).Length -lt $minBytes) { throw "Descarga incompleta: $url" }
    Move-Item -LiteralPath $partial -Destination $dest -Force
}
function First-File([string]$dir,[string]$name) {
    $item = Get-ChildItem -LiteralPath $dir -Recurse -File -Filter $name | Select-Object -First 1
    if (!$item) { throw "No se encontro $name en $dir" }
    return $item.FullName
}

# 1) llama.cpp CPU x64 build (official gh releases, no Ollama install).
# A stable GitHub release can have only nightly-tag.txt, not the binary assets.
# Search official RELEASES (including pre-releases), not /releases/latest only.
if (!(Test-Path (Join-Path $ai 'llama-cli.exe'))) {
    $headers = @{ 'User-Agent' = 'Auralis-Desktop-Packager/18' }
    $asset = $null
    $tag = ''
    try {
        $releases = @(Invoke-RestMethod -Uri 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=25' -Headers $headers)
        foreach ($release in $releases) {
            $matches = @($release.assets | Where-Object {
                $_.name -match '^llama-.+-bin-win-cpu-x64\.zip$' -and
                $_.browser_download_url -like 'https://github.com/ggml-org/llama.cpp/releases/download/*'
            } | Select-Object -First 1)
            if ($matches.Count -eq 1) {
                $asset = $matches[0]
                $tag = $release.tag_name
                break
            }
        }
    } catch {
        Write-Warning "No se pudo consultar la lista de releases oficiales: $($_.Exception.Message)"
    }
    if ($null -eq $asset) {
        # Stable, official fallback verified on the llama.cpp releases page.
        $knownTag = 'b12359'
        Write-Host "Buscando respaldo oficial de llama.cpp en $knownTag..." -ForegroundColor Cyan
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases/tags/$knownTag" -Headers $headers
        $matches = @($rel.assets | Where-Object {
            $_.name -eq "llama-$knownTag-bin-win-cpu-x64.zip" -and
            $_.browser_download_url -like 'https://github.com/ggml-org/llama.cpp/releases/download/*'
        } | Select-Object -First 1)
        if ($matches.Count -eq 1) { $asset = $matches[0]; $tag = $knownTag }
    }
    if ($null -eq $asset) {
        throw 'No se encontro llama.cpp CPU Windows x64 en las releases oficiales, incluida b12359. Revisa la conexion a GitHub y comparte el error.'
    }
    Write-Host "llama.cpp oficial seleccionado: $tag / $($asset.name)" -ForegroundColor Green
    $archive = Join-Path $cache $asset.name
    Download-Once $asset.browser_download_url $archive 1000000
    $temp = Join-Path $env:TEMP ('auralis-llama18-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp -Force | Out-Null
    try {
        Expand-Archive -LiteralPath $archive -DestinationPath $temp -Force
        $exe = First-File $temp 'llama-cli.exe'
        Copy-Item -Path (Join-Path (Split-Path -Parent $exe) '*') -Destination $ai -Recurse -Force
    } finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
}
if (!(Test-Path (Join-Path $ai 'llama-cli.exe'))) { throw 'Falta llama-cli.exe' }

# 2) Qwen2.5 Instruct Q4_K_M. Official Qwen distribution.
$model = Join-Path $ai 'qwen2.5-1.5b-instruct-q4_k_m.gguf'
Download-Once 'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf' $model 800000000

# Windows 10 built-in tar.exe can lack bzip2 support. Rather than requiring
# extra software to be INSTALLED, bootstrap an official PORTABLE 7-Zip console
# extractor. 7zr.exe handles .7z; the official Extra package provides 7za.exe,
# which can open BOTH bzip2 and tar archives. The helper is only for the packager.
function Get-Portable-7za {
    $binDir = Join-Path $cache 'herramientas-7zip'
    $seven = Join-Path $binDir '7za.exe'
    if (Test-Path -LiteralPath $seven) { return $seven }
    New-Item -ItemType Directory -Path $binDir -Force | Out-Null

    # Both files are official 7-Zip release artifacts, not unofficial mirrors.
    $tag = '26.06'
    $rootUrl = "https://github.com/ip7z/7zip/releases/download/$tag"
    $bootstrap = Join-Path $cache '7zr-26.06.exe'
    $extra = Join-Path $cache '7z2606-extra.7z'
    Download-Once "$rootUrl/7zr.exe" $bootstrap 200000
    Download-Once "$rootUrl/7z2606-extra.7z" $extra 300000

    $work = Join-Path $env:TEMP ('auralis-7zip18-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    try {
        Write-Host 'Preparando extractor 7-Zip oficial (solo durante el empaquetado)...' -ForegroundColor Cyan
        & $bootstrap 'x' $extra ('-o' + $work) '-y' | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'No se pudo abrir 7-Zip Extra con 7zr.' }
        $found = First-File $work '7za.exe'
        Copy-Item -LiteralPath $found -Destination $seven -Force
        if ((Get-Item -LiteralPath $seven).Length -lt 200000) { throw '7za.exe extraido de forma incompleta.' }
        return $seven
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
function Expand-Official-TarBz2([string]$archive,[string]$destination) {
    $seven = Get-Portable-7za
    # First layer: filename.tar.bz2 -> filename.tar
    # Second layer: filename.tar -> expected files.
    $work = Join-Path $env:TEMP ('auralis-bzip18-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    try {
        Write-Host ("Descomprimiendo " + [IO.Path]::GetFileName($archive) + ' (bzip2)...') -ForegroundColor Cyan
        & $seven 'x' $archive ('-o' + $work) '-y' | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Fallo al extraer bzip2: $archive" }
        $tars = @(Get-ChildItem -LiteralPath $work -File -Filter '*.tar')
        if ($tars.Count -ne 1) { throw "Se esperaba un archivo .tar al abrir $archive; encontrados: $($tars.Count)" }
        Write-Host 'Descomprimiendo contenido TAR...' -ForegroundColor Cyan
        & $seven 'x' $tars[0].FullName ('-o' + $destination) '-y' | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Fallo al extraer tar: $($tars[0].FullName)" }
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 3) sherpa-onnx MT Windows binaries (runtime includes its dependencies).
if (!(Test-Path (Join-Path $voice 'sherpa-onnx-offline-tts.exe'))) {
    $sherpaArchive = Join-Path $cache 'sherpa-onnx-v1.13.5-win-x64-shared-MT-Release.tar.bz2'
    Download-Once 'https://github.com/k2-fsa/sherpa-onnx/releases/download/v1.13.5/sherpa-onnx-v1.13.5-win-x64-shared-MT-Release.tar.bz2' $sherpaArchive 1000000
    $temp = Join-Path $env:TEMP ('auralis-sherpa18-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp -Force | Out-Null
    try {
        Expand-Official-TarBz2 $sherpaArchive $temp
        $exe = First-File $temp 'sherpa-onnx-offline-tts.exe'
        Copy-Item -Path (Join-Path (Split-Path -Parent $exe) '*') -Destination $voice -Recurse -Force
    } finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
}

# 4) Multilingual Kokoro INT8 with Spanish voice ef_dora (speaker 28).
if (!(Test-Path (Join-Path $voice 'model\model.int8.onnx'))) {
    $modelArchive = Join-Path $cache 'kokoro-int8-multi-lang-v1_0.tar.bz2'
    Download-Once 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_0.tar.bz2' $modelArchive 80000000
    $temp = Join-Path $env:TEMP ('auralis-kokoro18-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp -Force | Out-Null
    try {
        Expand-Official-TarBz2 $modelArchive $temp
        $onnx = First-File $temp 'model.int8.onnx'
        $modelDir = Split-Path -Parent $onnx
        New-Item -ItemType Directory -Path (Join-Path $voice 'model') -Force | Out-Null
        Copy-Item -Path (Join-Path $modelDir '*') -Destination (Join-Path $voice 'model') -Recurse -Force
    } finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
}
foreach ($f in @('model\model.int8.onnx','model\voices.bin','model\tokens.txt','model\lexicon-us-en.txt','model\lexicon-zh.txt','model\espeak-ng-data')) {
    if (!(Test-Path -LiteralPath (Join-Path $voice $f))) { throw "Falta archivo de Kokoro: $f" }
}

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
# Put identical, self-contained files in both distributables. Keep the Piper fallback.
foreach ($appdir in @((Join-Path $kit 'Auralis-Portable'),(Join-Path $env:LOCALAPPDATA 'Programs\Auralis'))) {
    if (!(Test-Path (Join-Path $appdir 'auralis.exe'))) { throw "Falta auralis.exe en $appdir" }
    New-Item -ItemType Directory -Force -Path (Join-Path $appdir 'ai') | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $appdir 'voice\kokoro') | Out-Null
    Copy-Item -Path (Join-Path $ai '*') -Destination (Join-Path $appdir 'ai') -Recurse -Force
    Copy-Item -Path (Join-Path $voice '*') -Destination (Join-Path $appdir 'voice\kokoro') -Recurse -Force
    Write-Host "Modelos locales incluidos en: $appdir" -ForegroundColor Green
}
Write-Host 'Modelos listos. En los equipos de los usuarios NO hay que instalar Ollama, Python ni Piper aparte.' -ForegroundColor Green
