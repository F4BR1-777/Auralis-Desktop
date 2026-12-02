# Copy only the two Fase 11 source files into the existing Git working tree.
# The user reviews git diff and git status before any push.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$src = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0\src\ui'
$repo = Join-Path $HOME 'Desktop\Auralis-GitHub\src\ui'
if (-not (Test-Path -LiteralPath $repo)) { throw "Repo folder missing: $repo" }
foreach ($file in @('nowplaying.rs','mod.rs')) {
    Copy-Item -LiteralPath (Join-Path $src $file) -Destination (Join-Path $repo $file) -Force
}
Write-Host 'Codigo copiado. Revisa los cambios antes de subirlos:'
Write-Host ('cd "' + (Join-Path $HOME 'Desktop\Auralis-GitHub') + '"')
Write-Host 'git diff -- src/ui/nowplaying.rs src/ui/mod.rs'
Write-Host 'git status'
