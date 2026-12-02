# AURALIS - Letras 140% fijas + pasado con blur suave + padding interior
# Parche puntual para fases 1-6 + Letras Visibles v3.
# No reemplaza modulos enteros: solo fragmentos verificados.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'fuente\BitChord-PC-Official-rust-2.0'
$portable = Join-Path $root 'Auralis-Portable\auralis.exe'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\Auralis\auralis.exe'
$files = @('src\ui\karaoke.rs','src\ui\nowplaying.rs','src\ui\pages.rs','src\ui\lyric_prefs.rs')

if (Get-Process -Name auralis -ErrorAction SilentlyContinue) {
    throw 'Cierra Auralis completamente (incluida la bandeja del sistema) antes de actualizar.'
}
if (!(Test-Path -LiteralPath $portable -PathType Leaf)) { throw "Falta el ejecutable portable: $portable" }
if (!(Test-Path -LiteralPath (Join-Path $project 'Cargo.toml') -PathType Leaf)) { throw "Falta el proyecto Rust: $project" }
foreach ($f in $files) {
    if (!(Test-Path -LiteralPath (Join-Path $project $f) -PathType Leaf)) { throw "Falta fuente: $f" }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-LF([string]$path) {
    return [System.IO.File]::ReadAllText($path).Replace("`r`n", "`n")
}
function Replace-Once([string]$source, [string]$old, [string]$replacement, [string]$label) {
    $first = $source.IndexOf($old, [StringComparison]::Ordinal)
    if ($first -lt 0) { throw "No se encontro '$label'. Revisa si ya aplicaste el parche o si falta Letras Visibles v3. No se modificaron archivos." }
    if ($source.IndexOf($old, $first + $old.Length, [StringComparison]::Ordinal) -ge 0) {
        throw "Patron duplicado '$label'. No se modificaron archivos."
    }
    return $source.Substring(0, $first) + $replacement + $source.Substring($first + $old.Length)
}

$pathK = Join-Path $project $files[0]
$pathN = Join-Path $project $files[1]
$pathP = Join-Path $project $files[2]
$pathL = Join-Path $project $files[3]
$k = Read-LF $pathK
$n = Read-LF $pathN
$p = Read-LF $pathP
$l = Read-LF $pathL
if (-not $k.Contains('const AURALIS_LYRIC_BASE_MAX: f32 = 36.0;')) {
    throw 'Se necesita el parche previo de Letras Equilibradas + Letras Visibles v3 (base 36). No se modifico nada.'
}

# 1. Letras cantadas: se mantienen encima y visibles, con desenfoque moderado.
# El texto de la linea activa y el brillo de karaoke no se modifican.
$k2 = Replace-Once $k `
    '(dim.max(0.56), opacity.max(0.90), 0.0)' `
    '(0.64, 0.88, 1.6)' `
    'blur suave en letras anteriores'

# 2. Los cuatro lados del panel adquieren espacio interior. Responsive.
$panelReplacement = @'
        // Auralis: lyrics never touch the glass panel border, even in compact windows.
        let inset_x = (rect.width() * 0.045).clamp(16.0, 32.0);
        let inset_y = (rect.height() * 0.045).clamp(12.0, 28.0);
        let panel = rect.shrink2(vec2(inset_x, inset_y));
'@
$n2 = Replace-Once $n `
    'let panel = Rect::from_min_max(rect.min, pos2(rect.right(), rect.bottom() - 4.0));' `
    ($panelReplacement.TrimEnd()) `
    'padding interno del panel'

# 3. Se quita la fila del porcentaje, sin afectar ajustes de sincronizacion.
$oldSettings = @'
        setting_row(ui, "Text size", Some("Make the lyrics larger or smaller. Works on top of the theme's own size."), |ui| {
            let (min, max, step) = super::lyric_prefs::TEXT_SCALE;
            let v = &mut app.lyric_prefs.text_scale;
            if ui.add_enabled(*v < max - 0.01, egui::Button::new("+").min_size(vec2(28.0, 26.0))).on_hover_text("Larger").clicked() {
                *v = ((*v + step) * 10.0).round() / 10.0;
            }
            ui.label(egui::RichText::new(format!("{:.0}%", *v * 100.0)).font(theme::semibold(13.0)));
            if ui.add_enabled(*v > min + 0.01, egui::Button::new("−").min_size(vec2(28.0, 26.0))).on_hover_text("Smaller").clicked() {
                *v = ((*v - step) * 10.0).round() / 10.0;
            }
        });
        divider(ui);
'@
$p2 = Replace-Once $p $oldSettings '' 'eliminar Text size en Settings / Lyrics'

# 4. Fijar en 1.4 desde el perfil, incluso si habia una preferencia antigua.
# Se sigue guardando en el formato anterior para no romper datos existentes.
$l2 = Replace-Once $l `
    'pub const TEXT_SCALE: (f32, f32, f32) = (0.6, 1.8, 0.1);' `
    'pub const AURALIS_FIXED_LYRIC_SCALE: f32 = 1.4;' `
    'constante de porcentaje fijo'
$l2 = Replace-Once $l2 `
    'text_scale: get("lyric_scale").and_then(|v| v.parse::<f32>().ok()).unwrap_or(1.0).clamp(TEXT_SCALE.0, TEXT_SCALE.1),' `
    'text_scale: AURALIS_FIXED_LYRIC_SCALE,' `
    'escala fija 140 por ciento'

# Validar todo el contenido ANTES de tocar el proyecto.
$backup = Join-Path $root ('Respaldo-Letras-140-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backup -ErrorAction Stop | Out-Null
foreach ($f in $files) {
    $dst = Join-Path $backup $f
    New-Item -ItemType Directory -Path (Split-Path $dst -Parent) -Force -ErrorAction Stop | Out-Null
    Copy-Item -LiteralPath (Join-Path $project $f) -Destination $dst -ErrorAction Stop
}
Copy-Item -LiteralPath $portable -Destination (Join-Path $backup 'auralis-portable.exe') -ErrorAction Stop
$hasInstalled = Test-Path -LiteralPath $installed -PathType Leaf
if ($hasInstalled) {
    Copy-Item -LiteralPath $installed -Destination (Join-Path $backup 'auralis-instalado.exe') -ErrorAction Stop
}

$success = $false
try {
    $updated = @($k2, $n2, $p2, $l2)
    for ($i = 0; $i -lt $files.Length; $i++) {
        [System.IO.File]::WriteAllText((Join-Path $project $files[$i]), $updated[$i], $utf8)
    }
    Push-Location $project
    try {
        & cargo build --release --locked --target x86_64-pc-windows-msvc
        if ($LASTEXITCODE -ne 0) { throw 'La compilacion de Rust fallo. Se restauraran fuentes y EXE.' }
    } finally {
        Pop-Location
    }
    $built = Join-Path $project 'target\x86_64-pc-windows-msvc\release\auralis.exe'
    if (!(Test-Path -LiteralPath $built -PathType Leaf) -or (Get-Item -LiteralPath $built).Length -lt 100000) {
        throw 'No se encontro el nuevo ejecutable compilado.'
    }
    Copy-Item -LiteralPath $built -Destination $portable -Force -ErrorAction Stop
    if ($hasInstalled) {
        Copy-Item -LiteralPath $built -Destination $installed -Force -ErrorAction Stop
    }
    $success = $true
    Write-Host 'Auralis actualizado: 140% fijo, ajustes sin Text size, pasado difuminado y panel con padding.' -ForegroundColor Green
    Write-Host "Portable: $portable"
    if ($hasInstalled) { Write-Host "Escritorio (instalado): $installed" }
    Write-Host "Respaldo: $backup"
} finally {
    if (-not $success) {
        foreach ($f in $files) {
            Copy-Item -LiteralPath (Join-Path $backup $f) -Destination (Join-Path $project $f) -Force
        }
        Copy-Item -LiteralPath (Join-Path $backup 'auralis-portable.exe') -Destination $portable -Force
        if ($hasInstalled) {
            Copy-Item -LiteralPath (Join-Path $backup 'auralis-instalado.exe') -Destination $installed -Force
        }
        Write-Warning "Se restauro el proyecto anterior desde: $backup"
    }
}
