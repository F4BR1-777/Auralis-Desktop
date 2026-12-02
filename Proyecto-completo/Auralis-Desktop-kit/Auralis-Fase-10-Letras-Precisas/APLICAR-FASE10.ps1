# Auralis Fase 10 — Karaoke preciso cuando no existen tiempos de palabra.
# Letras.com se abre en el navegador. No se extrae ni copia ninguna letra de terceros.
# Revise el script antes de ejecutarlo. Solo cambia dos archivos Rust conocidos.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'fuente\BitChord-PC-Official-rust-2.0'
$portable = Join-Path $root 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$manifest = Join-Path $PSScriptRoot 'cambios.json'

if (Get-Process -Name 'auralis' -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente, incluida la bandeja del sistema.'
}
foreach ($p in @($manifest, $portable, (Join-Path $project 'Cargo.toml'))) {
    if (!(Test-Path -LiteralPath $p -PathType Leaf)) { throw "No se encontro: $p" }
}
if (!(Get-Command cargo -ErrorAction SilentlyContinue)) {
    throw 'No se encontro cargo (Rust). Abre PowerShell donde funcione cargo.'
}

# Verificar todas las sustituciones antes de escribir cualquier archivo.
$changes = (Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json).changes
$contents = @{}
foreach ($c in $changes) {
    $file = Join-Path $project ([string]$c.file)
    if (!$contents.ContainsKey($file)) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Falta archivo: $file" }
        $contents[$file] = [System.IO.File]::ReadAllText($file).Replace("`r`n", "`n")
    }
    $text = [string]$contents[$file]
    $old = [string]$c.old
    $new = [string]$c.new
    # Idempotencia: si ya esta aplicada esta mejora, no duplicar enlaces ni cambios.
    if ($text.Contains($new)) { continue }
    $index = $text.IndexOf($old, [StringComparison]::Ordinal)
    if ($index -lt 0) {
        throw "No se encontro el codigo esperado para '$($c.label)'. No se modifico nada. Verifica que tengas Fase 9."
    }
    if ($text.IndexOf($old, $index + $old.Length, [StringComparison]::Ordinal) -ge 0) {
        throw "Coincidencia ambigua para '$($c.label)'. No se modifico nada."
    }
    $contents[$file] = $text.Substring(0, $index) + $new + $text.Substring($index + $old.Length)
}

$backup = Join-Path $root ('Respaldo-Fase10-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
foreach ($file in $contents.Keys) {
    $relative = $file.Substring($project.Length).TrimStart('\')
    $dest = Join-Path $backup $relative
    New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
    Copy-Item -LiteralPath $file -Destination $dest
}
Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable.exe')
$installedExists = Test-Path -LiteralPath $installed -PathType Leaf
if ($installedExists) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado.exe') }

$ok = $false
$utf8 = New-Object System.Text.UTF8Encoding($false)
try {
    foreach ($file in $contents.Keys) {
        [System.IO.File]::WriteAllText($file, [string]$contents[$file], $utf8)
    }
    Push-Location $project
    try {
        & cargo test --locked --target x86_64-pc-windows-msvc line_synced_words_are_not_artificially_staggered
        if ($LASTEXITCODE -ne 0) { throw 'La prueba de karaoke no paso. Se restaurara el codigo.' }
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'Fallo la compilacion. Se restaurara el codigo.' }
    } finally { Pop-Location }
    $exe = Join-Path $project 'target\x86_64-pc-windows-msvc\release\auralis.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf) -or (Get-Item $exe).Length -lt 100000) {
        throw 'No se encontro un EXE compilado valido.'
    }
    Copy-Item -LiteralPath $exe -Destination $portable -Force
    if ($installedExists) { Copy-Item -LiteralPath $exe -Destination $installed -Force }
    $expected = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    if ((Get-FileHash -LiteralPath $portable -Algorithm SHA256).Hash -ne $expected) {
        throw 'El ejecutable portable no coincide.'
    }
    if ($installedExists -and (Get-FileHash -LiteralPath $installed -Algorithm SHA256).Hash -ne $expected) {
        throw 'El ejecutable instalado no coincide.'
    }
    $ok = $true
    Write-Host 'Fase 10 instalada correctamente: karaoke por linea sin tiempos falsos y enlace Letras.com.' -ForegroundColor Green
    Write-Host "Portable: $portable"
    if ($installedExists) { Write-Host "Escritorio: $installed" }
    Write-Host "Respaldo: $backup"
    Write-Host "SHA256: $expected"
} finally {
    if (!$ok) {
        foreach ($file in $contents.Keys) {
            $relative = $file.Substring($project.Length).TrimStart('\')
            Copy-Item -LiteralPath (Join-Path $backup $relative) -Destination $file -Force
        }
        Copy-Item -LiteralPath (Join-Path $backup 'auralis-portable.exe') -Destination $portable -Force
        if ($installedExists) {
            Copy-Item -LiteralPath (Join-Path $backup 'auralis-instalado.exe') -Destination $installed -Force
        }
        Write-Warning "Se intento restaurar la version anterior desde: $backup"
    }
}
