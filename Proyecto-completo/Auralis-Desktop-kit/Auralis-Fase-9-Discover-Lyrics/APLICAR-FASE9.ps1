# Auralis Fase 9 — Descubrir personal + letras limpias.
# Revisar antes de ejecutar. Solo cambia archivos de fuente conocidos y las dos copias locales del EXE.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'fuente\BitChord-PC-Official-rust-2.0'
$portable = Join-Path $root 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$manifest = Join-Path $PSScriptRoot 'cambios.json'
$newModule = Join-Path $project 'src\ui\discovery.rs'
$moduleFile = Join-Path $PSScriptRoot 'discovery.rs'

if (Get-Process -Name 'auralis' -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente, incluida la bandeja del sistema.'
}
foreach ($p in @($manifest, $moduleFile, $portable, (Join-Path $project 'Cargo.toml'))) {
    if (!(Test-Path -LiteralPath $p -PathType Leaf)) { throw "Falta archivo: $p" }
}
if (!(Get-Command cargo -ErrorAction SilentlyContinue)) { throw 'Cargo no esta disponible en PowerShell.' }

# Validar TODAS las sustituciones antes de escribir en disco.
$changes = (Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json).changes
$contents = @{}
foreach ($change in $changes) {
    $file = Join-Path $project ([string]$change.file)
    if (!$contents.ContainsKey($file)) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "No existe el fuente $file" }
        $contents[$file] = [System.IO.File]::ReadAllText($file).Replace("`r`n", "`n")
    }
    $text = [string]$contents[$file]
    $old = [string]$change.old
    $new = [string]$change.new
    $ix = $text.IndexOf($old, [StringComparison]::Ordinal)
    if ($ix -lt 0) {
        if ($text.Contains($new)) { continue } # Puede repetirse con seguridad.
        throw "No coincide el codigo para '$($change.label)'. NO se modifico nada. Contacta para adaptar el parche."
    }
    if ($text.IndexOf($old, $ix + $old.Length, [StringComparison]::Ordinal) -ge 0) {
        throw "Patron ambiguo para '$($change.label)'. NO se modifico nada."
    }
    $contents[$file] = $text.Substring(0, $ix) + $new + $text.Substring($ix + $old.Length)
}

$moduleAlreadyExists = Test-Path -LiteralPath $newModule -PathType Leaf
if ($moduleAlreadyExists) {
    $currentHash = (Get-FileHash -LiteralPath $newModule -Algorithm SHA256).Hash
    $expectedHash = (Get-FileHash -LiteralPath $moduleFile -Algorithm SHA256).Hash
    if ($currentHash -ne $expectedHash) {
        throw 'Ya existe src\ui\discovery.rs con cambios distintos. NO se sobrescribira.'
    }
}

$backup = Join-Path $root ('Respaldo-Fase9-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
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

$done = $false
$utf8 = New-Object System.Text.UTF8Encoding($false)
try {
    foreach ($file in $contents.Keys) {
        [System.IO.File]::WriteAllText($file, [string]$contents[$file], $utf8)
    }
    if (!$moduleAlreadyExists) { Copy-Item -LiteralPath $moduleFile -Destination $newModule }

    Push-Location $project
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'Fallo la compilacion. Se restauraran los archivos originales.' }
    } finally { Pop-Location }

    $exe = Join-Path $project 'target\x86_64-pc-windows-msvc\release\auralis.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf) -or (Get-Item $exe).Length -lt 100000) {
        throw 'No se encontro un ejecutable compilado valido.'
    }
    Copy-Item -LiteralPath $exe -Destination $portable -Force
    if ($installedExists) { Copy-Item -LiteralPath $exe -Destination $installed -Force }
    $expected = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    if ((Get-FileHash -LiteralPath $portable -Algorithm SHA256).Hash -ne $expected) {
        throw 'La copia portable no coincide con lo compilado.'
    }
    if ($installedExists -and (Get-FileHash -LiteralPath $installed -Algorithm SHA256).Hash -ne $expected) {
        throw 'La copia instalada no coincide con lo compilado.'
    }
    $done = $true
    Write-Host 'Fase 9 instalada: Descubrir personalizado y letras limpias.' -ForegroundColor Green
    Write-Host "Portable: $portable"
    if ($installedExists) { Write-Host "Escritorio (instalado): $installed" }
    Write-Host "Respaldo: $backup"
    Write-Host "SHA256: $expected"
} finally {
    if (-not $done) {
        foreach ($file in $contents.Keys) {
            $relative = $file.Substring($project.Length).TrimStart('\')
            Copy-Item -LiteralPath (Join-Path $backup $relative) -Destination $file -Force
        }
        if (!$moduleAlreadyExists -and (Test-Path -LiteralPath $newModule)) {
            Remove-Item -LiteralPath $newModule -Force
        }
        Copy-Item -LiteralPath (Join-Path $backup 'auralis-portable.exe') -Destination $portable -Force
        if ($installedExists) {
            Copy-Item -LiteralPath (Join-Path $backup 'auralis-instalado.exe') -Destination $installed -Force
        }
        Write-Warning "Se restauro la version anterior desde: $backup"
    }
}
