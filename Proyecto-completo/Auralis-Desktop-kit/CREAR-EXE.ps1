param([string]$Project = (Join-Path $PSScriptRoot 'fuente\BitChord-PC-Official-rust-2.0'))
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath (Join-Path $Project 'AURALIS.md'))) { throw 'Ejecuta COMPILAR.ps1 primero.' }
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) { throw 'Falta Rust con Cargo. Instala el toolchain MSVC y vuelve a abrir PowerShell.' }
Push-Location -LiteralPath $Project
try {
    # Cargo downloads locked dependencies; no external installer is run by this script.
    & cargo build --release --locked --target x86_64-pc-windows-msvc
    if ($LASTEXITCODE -ne 0) { throw 'Cargo no pudo compilar Auralis. Consulta el error anterior.' }
    $bin = Join-Path $Project 'target\x86_64-pc-windows-msvc\release'
    $dll = Get-ChildItem -Path (Join-Path $bin 'build\*\out\x64\WebView2Loader.dll') -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $dll) { $dll = Get-ChildItem -Path "$HOME\.cargo\registry\src\*\webview2-com-sys-*\x64\WebView2Loader.dll" -ErrorAction SilentlyContinue | Select-Object -First 1 }
    if (-not $dll) { throw 'No se encuentra WebView2Loader.dll en las dependencias compiladas.' }
    # The inherited Inno recipe expects target\release on x64.
    $stage = Join-Path $Project 'target\release'
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $bin 'auralis.exe') -Destination $stage -Force
    Copy-Item -LiteralPath $dll.FullName -Destination $stage -Force
    $portable = Join-Path $PSScriptRoot 'Auralis-Portable'
    New-Item -ItemType Directory -Path $portable -Force | Out-Null
    foreach ($f in @('auralis.exe','WebView2Loader.dll')) { Copy-Item -LiteralPath (Join-Path $stage $f) -Destination $portable -Force }
    foreach ($f in @('LICENSE','README.md','AURALIS.md','installer\portable.txt')) { Copy-Item -LiteralPath (Join-Path $Project $f) -Destination $portable -Force }
    Write-Host "Portable preparado: $portable\auralis.exe"
    $iscc = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    $isccPath = if ($iscc) { $iscc.Source } else { Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe' }
    if (Test-Path -LiteralPath $isccPath) {
        & $isccPath (Join-Path $Project 'installer\bitchord.iss')
        if ($LASTEXITCODE -ne 0) { throw 'El ejecutable portable esta listo, pero no se pudo crear el instalador.' }
        Write-Host "Instalador: $Project\installer\Output\Auralis-Setup-2.0.1.exe"
    } else { Write-Host 'Inno Setup no esta instalado; se genero solo la version portable.' }
} finally { Pop-Location }
