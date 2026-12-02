# Auralis 3.0 — Letras equilibradas (v2)
# Parche puntual: preserva todas las fases y reemplaza solo valores tipograficos.
# Ejecutar desde Auralis-Desktop-kit, despues de revisar el archivo.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'fuente\BitChord-PC-Official-rust-2.0'
$karaoke = Join-Path $project 'src\ui\karaoke.rs'
$nowPlaying = Join-Path $project 'src\ui\nowplaying.rs'
$exe = Join-Path $root 'Auralis-Portable\auralis.exe'

foreach ($path in @($karaoke, $nowPlaying, $exe)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Falta este archivo: $path"
    }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$sourceK = [System.IO.File]::ReadAllText($karaoke)
$sourceN = [System.IO.File]::ReadAllText($nowPlaying)

function Replace-One([string]$inputText, [string]$old, [string]$replacement, [string]$label) {
    $first = $inputText.IndexOf($old, [StringComparison]::Ordinal)
    if ($first -lt 0) { throw "No se encontro el codigo esperado: $label. No se modifico nada." }
    $another = $inputText.IndexOf($old, $first + $old.Length, [StringComparison]::Ordinal)
    if ($another -ge 0) { throw "Coincidencia ambigua: $label. No se modifico nada." }
    return $inputText.Replace($old, $replacement)
}

# Las letras se agrandan un poco, pero mantienen el ajuste de Settings > Lyrics > Text size.
$nextK = Replace-One $sourceK 'const AURALIS_LYRIC_BASE_MAX: f32 = 32.0;' 'const AURALIS_LYRIC_BASE_MAX: f32 = 36.0;' 'tamano sincronizado'
# Espaciado entre versos mas compacto (evita el exceso de aire de versiones anteriores).
$nextK = Replace-One $nextK 'padding: rem * 2.0 * (s.line_gap / 0.6).clamp(0.2, 3.0),' 'padding: rem * 1.35 * (s.line_gap / 0.6).clamp(0.2, 3.0),' 'separacion entre versos'
# Situa la linea actual un poco mas arriba y deja espacio para versos anteriores.
$nextK = Replace-One $nextK 'target_ratio: s.anchor.clamp(0.1, 0.7),' 'target_ratio: s.anchor.clamp(0.1, 0.7).min(0.42),' 'posicion vertical'
# Letras no sincronizadas: tamano algo mayor y menor separacion.
$nextN = Replace-One $sourceN 'let size = (32.0 * style.size.clamp(0.6, 1.6))' 'let size = (36.0 * style.size.clamp(0.6, 1.6))' 'tamano sin sincronizacion'
$nextN = Replace-One $nextN '.min(30.0)' '.min(34.0)' 'limite sin sincronizacion'
$nextN = Replace-One $nextN 'ui.add_space(size * 0.25);' 'ui.add_space(size * 0.16);' 'separacion sin sincronizacion'

$backup = Join-Path $root ('Respaldo-Letras-v2-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath $karaoke -Destination (Join-Path $backup 'karaoke.rs') -ErrorAction Stop
Copy-Item -LiteralPath $nowPlaying -Destination (Join-Path $backup 'nowplaying.rs') -ErrorAction Stop
Copy-Item -LiteralPath $exe -Destination (Join-Path $backup 'auralis.exe') -ErrorAction Stop

try {
    [System.IO.File]::WriteAllText($karaoke, $nextK, $utf8)
    [System.IO.File]::WriteAllText($nowPlaying, $nextN, $utf8)
    Push-Location $project
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'Fallo cargo build. Se restaurara el codigo anterior.' }
    } finally { Pop-Location }
    $built = Join-Path $project 'target\x86_64-pc-windows-msvc\release\auralis.exe'
    if (-not (Test-Path -LiteralPath $built -PathType Leaf)) { throw 'No se encontro el ejecutable compilado' }
    Copy-Item -LiteralPath $built -Destination $exe -Force -ErrorAction Stop
    Write-Host 'Auralis actualizado. Letras un poco mas grandes y espacios reducidos.' -ForegroundColor Green
    Write-Host "EXE: $exe"
    Write-Host "Respaldo: $backup"
} catch {
    Copy-Item -LiteralPath (Join-Path $backup 'karaoke.rs') -Destination $karaoke -Force
    Copy-Item -LiteralPath (Join-Path $backup 'nowplaying.rs') -Destination $nowPlaying -Force
    Copy-Item -LiteralPath (Join-Path $backup 'auralis.exe') -Destination $exe -Force
    throw
}
