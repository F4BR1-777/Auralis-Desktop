# Auralis Fase 16 - Voice Pack oficial sin Windows TTS.
# Compatible con Windows PowerShell 5.1. Lee el script antes de ejecutarlo.
# DESCARGAS: Piper Windows x64 oficial (~23 MB) + voz es_AR-daniela-high (~115 MB).
# No usa Fish Audio, claves API ni sintesis de voz de Windows.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$kit = Split-Path -Parent $PSScriptRoot
$src = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$ui = Join-Path $src 'src\ui'
$djPath = Join-Path $ui 'dj.rs'
$pagesPath = Join-Path $ui 'pages.rs'
$patchDj = Join-Path $PSScriptRoot 'src-ui\dj.rs'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$built = Join-Path $src 'target\x86_64-pc-windows-msvc\release\auralis.exe'
$iss = Join-Path $kit 'Auralis-Fase-7\Auralis.iss'
$cache = Join-Path $kit 'Auralis-Voice-Cache'
$archive = Join-Path $cache 'piper_windows_amd64.zip'
$model = Join-Path $cache 'es_AR-daniela-high.onnx'
$config = Join-Path $cache 'es_AR-daniela-high.onnx.json'
$card = Join-Path $cache 'MODEL_CARD'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$expectedPiper = 'f3c58906402b24f3a96d92145f58acba6d86c9b5db896d207f78dc80811efcea'

if (!(Test-Path (Join-Path $src 'Cargo.toml'))) { throw 'No se encontro el proyecto Rust de Auralis.' }
if (!(Test-Path $djPath) -or !(Test-Path $pagesPath)) { throw 'No se encontro Auralis DJ (Fase 14 o 15) en el codigo fuente.' }
if (!(Test-Path $patchDj)) { throw 'Falta el dj.rs del paquete.' }
if (Get-Process auralis -ErrorAction SilentlyContinue) { throw 'Cierra Auralis completamente desde el icono de la bandeja > Salir.' }
$oldDj = [IO.File]::ReadAllText($djPath, [Text.Encoding]::UTF8)
if (!$oldDj.Contains('pub fn tick(&mut self, app: &mut App') -or !$oldDj.Contains('pub fn speak(')) {
    throw 'La integracion DJ instalada no coincide con el parche; no se modificara.'
}
if ($oldDj.Contains('Auralis Fase 16') -or $oldDj.Contains('MIN_INTRO_INTERVAL')) {
    throw 'La Fase 16 parece estar ya aplicada. No la instales dos veces.'
}

New-Item -ItemType Directory -Path $cache -Force | Out-Null
function Download-Once([string]$url, [string]$dest, [long]$minSize) {
    if ((Test-Path $dest) -and (Get-Item $dest).Length -ge $minSize) { return }
    $partial = "$dest.download"
    if (Test-Path $partial) { Remove-Item -LiteralPath $partial -Force }
    Write-Host "Descargando desde la fuente oficial: $url" -ForegroundColor Cyan
    try {
        Invoke-WebRequest -Uri $url -OutFile $partial -UseBasicParsing
        if ((Get-Item $partial).Length -lt $minSize) { throw 'Descarga incompleta o inesperadamente pequena.' }
        Move-Item -LiteralPath $partial -Destination $dest -Force
    } finally {
        if (Test-Path $partial) { Remove-Item -LiteralPath $partial -Force }
    }
}

# Descarga y comprueba los componentes ANTES de modificar el codigo Rust.
Download-Once 'https://github.com/rhasspy/piper/releases/download/2023.11.14-2/piper_windows_amd64.zip' $archive 10000000
$hash = (Get-FileHash -Path $archive -Algorithm SHA256).Hash.ToLowerInvariant()
if ($hash -ne $expectedPiper) { throw "El ZIP de Piper no coincide con la suma SHA256 esperada: $hash. Borra el archivo y vuelve a descargarlo." }
$base = 'https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/es/es_AR/daniela/high'
Download-Once "$base/es_AR-daniela-high.onnx" $model 20000000
Download-Once "$base/es_AR-daniela-high.onnx.json" $config 500
Download-Once "$base/MODEL_CARD" $card 100
# Archivo fijado en la etiqueta v1.0.0, no en main, para que la voz no cambie entre PCs.
# Windows PowerShell 5.1 convierte las claves JSON ignorando mayusculas/minusculas.
# Los fonemas de Piper contienen claves distintas como "X" y "x"; ConvertFrom-Json falla.
# Piper valida el JSON al usarlo; aqui solo verificamos su estructura basica y sample_rate.
$configRaw = [IO.File]::ReadAllText($config, [Text.Encoding]::UTF8)
$sampleRate = [regex]::Match($configRaw, '"sample_rate"\s*:\s*(\d+)')
if (!$configRaw.TrimStart().StartsWith('{') -or !$configRaw.Contains('"audio"') -or
    !$sampleRate.Success -or [int]$sampleRate.Groups[1].Value -lt 8000 -or
    [int]$sampleRate.Groups[1].Value -gt 96000) {
    throw 'El JSON del modelo de voz es invalido o no tiene sample_rate valido.'
}

$unpack = Join-Path $env:TEMP ('auralis-piper-' + [guid]::NewGuid().ToString('N'))
$stageVoice = Join-Path $unpack 'voice'
New-Item -ItemType Directory -Path $stageVoice -Force | Out-Null
try {
    Expand-Archive -LiteralPath $archive -DestinationPath (Join-Path $unpack 'piper') -Force
    $engine = Get-ChildItem -Path (Join-Path $unpack 'piper') -Recurse -Filter 'piper.exe' -File | Select-Object -First 1
    if (!$engine) { throw 'No aparece piper.exe dentro de la descarga oficial.' }
    Copy-Item -Path (Join-Path $engine.Directory.FullName '*') -Destination $stageVoice -Recurse -Force
    Copy-Item -LiteralPath $model -Destination $stageVoice -Force
    Copy-Item -LiteralPath $config -Destination $stageVoice -Force
    Copy-Item -LiteralPath $card -Destination (Join-Path $stageVoice 'MODEL_CARD.txt') -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'LICENCIAS-VOZ.txt') -Destination $stageVoice -Force
    if (!(Test-Path (Join-Path $stageVoice 'piper.exe'))) { throw 'No se pudo preparar el motor de voz.' }

    $backup = Join-Path $kit ('Respaldo-Fase16-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Path $backup -Force | Out-Null
    Copy-Item -LiteralPath $djPath -Destination (Join-Path $backup 'dj.rs')
    Copy-Item -LiteralPath $pagesPath -Destination (Join-Path $backup 'pages.rs')
    if (Test-Path $iss) { Copy-Item -LiteralPath $iss -Destination (Join-Path $backup 'Auralis.iss') }
    if (Test-Path $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable-anterior.exe') }
    if (Test-Path $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado-anterior.exe') }

    try {
        $pages = [IO.File]::ReadAllText($pagesPath, [Text.Encoding]::UTF8).Replace("`r`n", "`n")
        # Acepta tanto Fase 14.2 como Fase 15 (con o sin parche de contador visual).
        $patterns = @(
            @('setting_row\(ui, "Activar Auralis DJ", Some\("[^"\r\n]*"\)', 'setting_row(ui, "Activar Auralis DJ", Some("Activo por defecto: Auralis DJ habla al iniciar su sesion y luego cada 7 a 10 canciones, sin contar segundos.")'),
            @('setting_row\(ui, "Voz del DJ", Some\("[^"\r\n]*"\)', 'setting_row(ui, "Voz del DJ", Some("Voz oficial Auralis (Piper), incluida en el programa. No utiliza las voces de Windows ni requiere internet.")'),
            @('setting_row\(ui, "Presentar la cancion", Some\("[^"\r\n]*"\)', 'setting_row(ui, "Presentar la cancion", Some("Escucha ahora la voz oficial incluida, sin esperar al siguiente bloque de musica.")')
        )
        foreach ($entry in $patterns) {
            $regex = [regex]::new($entry[0])
            $hits = $regex.Matches($pages).Count
            if ($hits -ne 1) { throw "No se pudo actualizar un bloque de Ajustes ($hits coincidencias): $($entry[0])" }
            $pages = $regex.Replace($pages, $entry[1], 1)
        }
        # Quita el indicador, incluso si la Fase 15.1 no estaba aplicada.
        $visual = @'
        if app.dj.enabled {
            ui.label(egui::RichText::new(app.dj.progress()).color(theme::text_dim()));
            ui.add_space(8.0);
        }
'@
        $pages = $pages.Replace($visual, '')
        if ($pages.Contains('app.dj.progress()')) { throw 'Existe otro contador de progreso distinto. No se modificara de forma insegura.' }
        if (!$pages.Contains('setting_row(ui, "Modo DJ automatico"')) {
            $needle = '        setting_row(ui, "Presentar la cancion",'
            $row = @'
        setting_row(ui, "Modo DJ automatico", Some("Inicia una sesion de musica seleccionada automaticamente por Auralis DJ."), |ui| {
            if app.dj.session_mode {
                if pill(ui, "Finalizar DJ", None, false).clicked() {
                    app.dj.end_session();
                    app.toast("Modo DJ finalizado; sigue sonando la cancion actual");
                }
            } else if pill(ui, "Iniciar DJ", None, false).clicked() {
                app.dj.begin_session();
                app.toast("Auralis DJ: preparando la seleccion musical");
            }
        });
        divider(ui);
'@
            if (!$pages.Contains($needle)) { throw 'No se encontro donde agregar el boton Modo DJ.' }
            $pages = $pages.Replace($needle, ($row.TrimEnd("`r", "`n") + "`n" + $needle))
        }
        [IO.File]::WriteAllText($pagesPath, $pages, $utf8)
        Copy-Item -LiteralPath $patchDj -Destination $djPath -Force

        Write-Host 'Codigo Fase 16 aplicado. Compilando Rust...' -ForegroundColor Cyan
        Push-Location $src
        try {
            & cargo build --release --locked --target x86_64-pc-windows-msvc
            if ($LASTEXITCODE -ne 0) { throw "Cargo fallo con codigo $LASTEXITCODE" }
        } finally { Pop-Location }
        if (!(Test-Path $built)) { throw 'Cargo no genero el ejecutable esperado.' }

        foreach ($dest in @($portable, $installed)) {
            $folder = Split-Path -Parent $dest
            if (!(Test-Path $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
            $vdir = Join-Path $folder 'voice'
            if (Test-Path $vdir) { Remove-Item $vdir -Recurse -Force }
            New-Item -ItemType Directory -Path $vdir -Force | Out-Null
            Copy-Item -Path (Join-Path $stageVoice '*') -Destination $vdir -Recurse -Force
            Copy-Item -LiteralPath $built -Destination $dest -Force
            Write-Host "Actualizado Auralis y voz: $folder" -ForegroundColor Green
        }
        # Asegura que el instalador futuro lleve LA MISMA voz para cualquier PC.
        if (Test-Path $iss) {
            $installer = [IO.File]::ReadAllText($iss, [Text.Encoding]::UTF8)
            $voiceLine = 'Source: "..\Auralis-Portable\voice\*"; DestDir: "{app}\voice"; Flags: ignoreversion recursesubdirs createallsubdirs'
            if (!$installer.Contains('Auralis-Portable\voice\*')) {
                $installer = $installer.Replace("[Files]", "[Files]`r`n$voiceLine")
                [IO.File]::WriteAllText($iss, $installer, $utf8)
            }
        }
        Write-Host "Fase 16 instalada correctamente. Respaldo: $backup" -ForegroundColor Green
        Write-Host 'El instalador futuro debe recompilarse para distribuir tambien la voz.' -ForegroundColor Yellow
    } catch {
        Write-Warning "Fallo la Fase 16: $($_.Exception.Message)"
        Copy-Item -LiteralPath (Join-Path $backup 'dj.rs') -Destination $djPath -Force
        Copy-Item -LiteralPath (Join-Path $backup 'pages.rs') -Destination $pagesPath -Force
        if (Test-Path (Join-Path $backup 'Auralis.iss')) { Copy-Item -LiteralPath (Join-Path $backup 'Auralis.iss') -Destination $iss -Force }
        $oldPortable = Join-Path $backup 'auralis-portable-anterior.exe'
        $oldInstalled = Join-Path $backup 'auralis-instalado-anterior.exe'
        if (Test-Path $oldPortable) { Copy-Item $oldPortable $portable -Force }
        if (Test-Path $oldInstalled) { Copy-Item $oldInstalled $installed -Force }
        Write-Warning 'Se restauraron codigo y ejecutables respaldados. Los archivos de voz descargados quedan en cache.'
        throw
    }
} finally {
    if (Test-Path $unpack) { Remove-Item $unpack -Recurse -Force -ErrorAction SilentlyContinue }
}
