# Auralis: letras visibles v3 - parche puntual sin reemplazar los modulos completos.
# Conserva las fases 1-6 y el fix del selector Portada / Letras / Cola.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$proj = Join-Path $root 'fuente\BitChord-PC-Official-rust-2.0'
$karaoke = Join-Path $proj 'src\ui\karaoke.rs'
$nowPlaying = Join-Path $proj 'src\ui\nowplaying.rs'
$exe = Join-Path $root 'Auralis-Portable\auralis.exe'
foreach ($p in @($karaoke, $nowPlaying, $exe)) {
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw "Archivo no encontrado: $p" }
}
$utf8 = New-Object System.Text.UTF8Encoding($false)
$k = [System.IO.File]::ReadAllText($karaoke)
$n = [System.IO.File]::ReadAllText($nowPlaying)
function Replace-Once([string]$inputText, [string]$old, [string]$new, [string]$name) {
    $ix = $inputText.IndexOf($old, [StringComparison]::Ordinal)
    if ($ix -lt 0) { throw "No se encontro el patron: $name. No se cambio el proyecto." }
    if ($inputText.IndexOf($old, $ix + $old.Length, [StringComparison]::Ordinal) -ge 0) {
        throw "Patron ambiguo: $name. No se cambio el proyecto."
    }
    return $inputText.Substring(0, $ix) + $new + $inputText.Substring($ix + $old.Length)
}
# Tamaño consistente al 100 % en distintos temas. Por accesibilidad, el porcentaje
# sigue disponible, pero NO es necesario cambiarlo para ver 36 puntos.
if (-not $k.Contains('const AURALIS_LYRIC_BASE_MAX: f32 = 36.0;')) {
    throw 'Se necesita Letras Equilibradas v2 (base 36 pt). No se cambiaron archivos.'
}
$k2 = Replace-Once $k `
    'let rounded = (size.min(AURALIS_LYRIC_BASE_MAX) * scale).round().max(1.0);' `
    'let rounded = (AURALIS_LYRIC_BASE_MAX.min(cap) * scale).round().max(1.0);' `
    'tamaño a 36 pt estable'
# Menos espacio entre versos, sin romper el scroll ni los tiempos.
$k2 = Replace-Once $k2 `
    'padding: rem * 1.35 * (s.line_gap / 0.6).clamp(0.2, 3.0),' `
    'padding: rem * 1.10 * (s.line_gap / 0.6).clamp(0.2, 3.0),' `
    'espaciado compacto'
# Despues del calculo de tema: pasado se mantiene visible, futuro suavemente atenuado.
# No modifica la deteccion de linea activa, tiempos, karaoke, clicks ni scroll.
$needle = '            // Line scale: 0.95 at rest, 1 while sung (enter at its start, exit when it ends);'
$insert = @'
            // Auralis: keep previously sung lines readable above the active lyric.
            // The theme may set past-line opacity almost to zero or blur it heavily.
            let (dim, opacity, blur) = if !user && active_line.is_some_and(|a| i < a) {
                (dim.max(0.56), opacity.max(0.90), 0.0)
            } else if !user && active_line.is_some_and(|a| i > a) {
                (dim.max(0.28), opacity.max(0.70), blur.min(1.8))
            } else {
                (dim, opacity, blur)
            };

'@
$k2 = Replace-Once $k2 $needle ($insert + $needle) 'visibilidad del pasado'
# No sincronizadas: 34 pt a 100%, independientemente de los tamanos del tema.
$oldPlain = @'
        let size = (36.0 * style.size.clamp(0.6, 1.6))
            .min(34.0)
            .min(rect.width() / 12.5)
            * app.lyric_prefs.text_scale;
'@
$newPlain = @'
        let size = 34.0_f32.min(rect.width() / 12.5)
            * app.lyric_prefs.text_scale;
'@
$n2 = Replace-Once $n $oldPlain $newPlain 'tamaño fijo de letras no sincronizadas'
# Respaldar antes de tocar codigo o ejecutable. Comprobar en compilacion real.
$backup = Join-Path $root ('Respaldo-Letras-v3-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath $karaoke -Destination (Join-Path $backup 'karaoke.rs') -ErrorAction Stop
Copy-Item -LiteralPath $nowPlaying -Destination (Join-Path $backup 'nowplaying.rs') -ErrorAction Stop
Copy-Item -LiteralPath $exe -Destination (Join-Path $backup 'auralis.exe') -ErrorAction Stop
try {
    [System.IO.File]::WriteAllText($karaoke, $k2, $utf8)
    [System.IO.File]::WriteAllText($nowPlaying, $n2, $utf8)
    Push-Location $proj
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'Cargo no logro compilar Auralis' }
    } finally { Pop-Location }
    $built = Join-Path $proj 'target\x86_64-pc-windows-msvc\release\auralis.exe'
    if (-not (Test-Path -LiteralPath $built -PathType Leaf)) { throw 'No se encontro el nuevo EXE' }
    Copy-Item -LiteralPath $built -Destination $exe -Force -ErrorAction Stop
    Write-Host 'Auralis actualizado: tamaño a 100 % estable, letras pasadas visibles.' -ForegroundColor Green
    Write-Host "Ejecutable: $exe"
    Write-Host "Respaldo: $backup"
} catch {
    Copy-Item -LiteralPath (Join-Path $backup 'karaoke.rs') -Destination $karaoke -Force
    Copy-Item -LiteralPath (Join-Path $backup 'nowplaying.rs') -Destination $nowPlaying -Force
    Copy-Item -LiteralPath (Join-Path $backup 'auralis.exe') -Destination $exe -Force
    throw
}
