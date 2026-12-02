# Auralis Fase 8: Smart Karaoke, actualiza la version portable e instalada.
# Todas las sustituciones se validan ANTES de tocar archivos. Sin claves ni cookies.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$proj = Join-Path $root 'fuente\BitChord-PC-Official-rust-2.0'
$portable = Join-Path $root 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$manifest = Join-Path $PSScriptRoot 'cambios.json'
if (Get-Process -Name auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis por completo, incluida la bandeja del sistema.'
}
foreach ($p in @($manifest,$portable,(Join-Path $proj 'Cargo.toml'))) {
    if (!(Test-Path -LiteralPath $p -PathType Leaf)) { throw "No se encontro $p" }
}
if (!(Get-Command cargo -ErrorAction SilentlyContinue)) { throw 'No se encontro cargo (Rust) en PATH.' }
$changes = (Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json).changes
$contents = @{}
foreach ($c in $changes) {
    $full = Join-Path $proj $c.file
    if (!$contents.ContainsKey($full)) {
        if (!(Test-Path -LiteralPath $full -PathType Leaf)) { throw "Falta fuente: $full" }
        $contents[$full] = [System.IO.File]::ReadAllText($full).Replace("`r`n", "`n")
    }
    $text = $contents[$full]
    $old = [string]$c.old
    $ix = $text.IndexOf($old,[StringComparison]::Ordinal)
    if ($ix -lt 0) { throw "No se encontro '$($c.label)'. Verifica que hayas aplicado Fase 7 y Letras-140. No se cambiaron archivos." }
    if ($text.IndexOf($old,$ix+$old.Length,[StringComparison]::Ordinal) -ge 0) { throw "Patron ambiguo '$($c.label)'." }
    $contents[$full] = $text.Substring(0,$ix) + [string]$c.new + $text.Substring($ix+$old.Length)
}
$backup = Join-Path $root ('Respaldo-Smart-Karaoke-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
foreach ($full in $contents.Keys) {
    $relative = $full.Substring($proj.Length).TrimStart('\')
    $dst = Join-Path $backup $relative
    New-Item -ItemType Directory -Path (Split-Path $dst -Parent) -Force | Out-Null
    Copy-Item -LiteralPath $full -Destination $dst
}
Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable.exe')
$installedExists = Test-Path -LiteralPath $installed -PathType Leaf
if ($installedExists) { Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado.exe') }
$ok = $false
$utf8 = New-Object System.Text.UTF8Encoding($false)
try {
    foreach ($full in $contents.Keys) {
        [System.IO.File]::WriteAllText($full,$contents[$full],$utf8)
    }
    Push-Location $proj
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'Rust no logro compilar Auralis.' }
    } finally { Pop-Location }
    $exe = Join-Path $proj 'target\x86_64-pc-windows-msvc\release\auralis.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf) -or (Get-Item $exe).Length -lt 100000) {
        throw 'No se encontro el EXE compilado.'
    }
    Copy-Item -LiteralPath $exe -Destination $portable -Force
    if ($installedExists) { Copy-Item -LiteralPath $exe -Destination $installed -Force }
    $ok = $true
    Write-Host 'Auralis Fase 8 actualizada: Smart Karaoke' -ForegroundColor Green
    Write-Host "Portable: $portable"
    if ($installedExists) { Write-Host "Instalado: $installed" }
    Write-Host "Respaldo: $backup"
} finally {
    if (-not $ok) {
        foreach ($full in $contents.Keys) {
            $relative = $full.Substring($proj.Length).TrimStart('\')
            Copy-Item -LiteralPath (Join-Path $backup $relative) -Destination $full -Force
        }
        Copy-Item -LiteralPath (Join-Path $backup 'auralis-portable.exe') -Destination $portable -Force
        if ($installedExists) {
            Copy-Item -LiteralPath (Join-Path $backup 'auralis-instalado.exe') -Destination $installed -Force
        }
        Write-Warning "Se restauraron fuentes y EXE desde: $backup"
    }
}
