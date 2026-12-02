$ErrorActionPreference = 'Stop'

$kit = Join-Path $HOME 'Desktop\Auralis-Desktop-kit'
$source = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0'
$main = Join-Path $source 'src\main.rs'
$mutexSource = Join-Path $source 'src\single_instance.rs'
$manifest = Join-Path $source 'Cargo.toml'
$portable = Join-Path $kit 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$bundled = Join-Path $PSScriptRoot 'single_instance.rs'
$compiled = Join-Path $source 'target\x86_64-pc-windows-msvc\release\auralis.exe'

foreach ($file in @($main, $manifest, $bundled)) {
    if (-not (Test-Path -LiteralPath $file)) { throw "Falta archivo requerido: $file" }
}
if (Get-Process auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente (clic derecho en el icono de la bandeja > Salir) antes de aplicar la correccion.'
}
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
    throw 'No se encuentra Cargo en PowerShell. Abre un terminal donde Rust/Cargo funcione.'
}

$backup = Join-Path $kit ('Respaldo-Instancia-Unica-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
$hadMutex = Test-Path -LiteralPath $mutexSource
Copy-Item -LiteralPath $main -Destination (Join-Path $backup 'main.rs')
Copy-Item -LiteralPath $manifest -Destination (Join-Path $backup 'Cargo.toml')
if ($hadMutex) { Copy-Item -LiteralPath $mutexSource -Destination (Join-Path $backup 'single_instance.rs') }
if (Test-Path -LiteralPath $portable) { Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable.exe') }
if (Test-Path -LiteralPath $installed) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado.exe') }

$utf8 = New-Object System.Text.UTF8Encoding($false)
$modified = $false
try {
    $mainText = [System.IO.File]::ReadAllText($main).Replace("`r`n", "`n")
    $manifestText = [System.IO.File]::ReadAllText($manifest).Replace("`r`n", "`n")

    if ($mainText.Contains('mod single_instance;') -or $mainText.Contains('let _auralis_instance_guard =')) {
        throw 'Esta proteccion ya aparece en main.rs. No se aplicaran parches duplicados.'
    }
    $mainAnchor = "mod tray;`n"
    $entryAnchor = '    // A party link ('
    if (-not $mainText.Contains($mainAnchor)) { throw 'No se encontro el modulo tray en main.rs.' }
    if (-not $mainText.Contains($entryAnchor)) { throw 'No se encontro el punto de inicio esperado en main.rs.' }

    $mainText = $mainText.Replace($mainAnchor, "mod tray;`n#[cfg(windows)]`nmod single_instance;`n")
    $guardBlock = @'
    // Prevent a second player from starting before the show-window pipe is ready.
    // Child-process webviews have already returned above and are unaffected.
    #[cfg(windows)]
    let _auralis_instance_guard = {
        let relaunch = std::env::args_os().any(|a| a == deeplink::RELAUNCH_FLAG);
        let incoming_link = deeplink::from_args().map(|link| link.url());
        let mut acquired = None;
        for _ in 0..60 {
            match single_instance::try_acquire() {
                Ok(Some(guard)) => { acquired = Some(guard); break; }
                Ok(None) => {
                    if !relaunch {
                        let delivered = match &incoming_link {
                            Some(url) => deeplink::forward_to_running(url),
                            None => deeplink::forward_show(),
                        };
                        if delivered { return Ok(()); }
                    }
                    std::thread::sleep(std::time::Duration::from_millis(100));
                }
                Err(error) => {
                    eprintln!("Auralis: single-instance guard failed: {error}");
                    return Ok(());
                }
            }
        }
        match acquired {
            Some(guard) => guard,
            None => return Ok(()),
        }
    };
'@
    $mainText = $mainText.Replace($entryAnchor, $guardBlock + "`n" + $entryAnchor)

    $lines = $manifestText.Split("`n")
    $foundWindows = 0
    for ($i=0; $i -lt $lines.Length; $i++) {
        if ($lines[$i] -match '^windows\s*=\s*\{.*Win32_Foundation') {
            $foundWindows++
            if ($lines[$i] -notmatch 'Win32_System_Threading') {
                $lines[$i] = $lines[$i] -replace '\] \}$', ', "Win32_System_Threading"] }'
            }
        }
    }
    if ($foundWindows -ne 1 -or ($lines -join "`n") -notmatch 'Win32_System_Threading') {
        throw 'No se pudo actualizar con seguridad la lista de funciones de Windows en Cargo.toml.'
    }
    $manifestText = $lines -join "`n"

    [System.IO.File]::WriteAllText($main, $mainText, $utf8)
    [System.IO.File]::WriteAllText($manifest, $manifestText, $utf8)
    Copy-Item -LiteralPath $bundled -Destination $mutexSource -Force
    $modified = $true

    Write-Host 'Aplicada la proteccion de instancia unica. Compilando Rust...' -ForegroundColor Cyan
    Push-Location $source
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw "Cargo fallo (codigo $LASTEXITCODE)." }
    } finally {
        Pop-Location
    }
    if (-not (Test-Path -LiteralPath $compiled)) { throw "No aparece el ejecutable compilado: $compiled" }

    # Copy only after successful compilation and while no Auralis process is running.
    if (Get-Process auralis -ErrorAction SilentlyContinue) {
        throw 'Auralis se abrio durante la compilacion. Cierralo por completo y repite el proceso.'
    }
    foreach ($destination in @($portable, $installed)) {
        if (Test-Path -LiteralPath (Split-Path $destination -Parent)) {
            Copy-Item -LiteralPath $compiled -Destination $destination -Force
            Write-Host "Actualizado: $destination" -ForegroundColor Green
        } else {
            Write-Warning "La carpeta de destino no existe: $destination"
        }
    }
    Write-Host "Listo. Respaldo: $backup" -ForegroundColor Green
    Write-Host 'Prueba: abre Auralis, oculta la ventana y abre el icono del escritorio otra vez.'
} catch {
    Write-Warning "Ocurrio un error: $_"
    Write-Warning 'Restaurando codigo fuente y ejecutables desde el respaldo...'
    Copy-Item -LiteralPath (Join-Path $backup 'main.rs') -Destination $main -Force
    Copy-Item -LiteralPath (Join-Path $backup 'Cargo.toml') -Destination $manifest -Force
    if ($hadMutex) {
        Copy-Item -LiteralPath (Join-Path $backup 'single_instance.rs') -Destination $mutexSource -Force
    } elseif (Test-Path -LiteralPath $mutexSource) {
        Remove-Item -LiteralPath $mutexSource -Force
    }
    foreach ($pair in @(@('auralis-portable.exe',$portable), @('auralis-instalado.exe',$installed))) {
        $old = Join-Path $backup $pair[0]
        if (Test-Path -LiteralPath $old) { Copy-Item -LiteralPath $old -Destination $pair[1] -Force }
    }
    throw
}
