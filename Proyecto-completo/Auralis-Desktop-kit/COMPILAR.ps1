param([string]$OriginalZip = "", [switch]$SoloPreparar)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (-not $OriginalZip) {
    $candidates = @((Join-Path $root 'BitChord-PC-Official-rust-2.0.zip'), (Join-Path (Split-Path $root -Parent) 'BitChord-PC-Official-rust-2.0.zip'), (Join-Path $HOME 'Downloads\BitChord-PC-Official-rust-2.0.zip'))
    $OriginalZip = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not $OriginalZip) { $OriginalZip = Read-Host 'Ruta del ZIP original BitChord-PC-Official-rust-2.0.zip' }
}
$OriginalZip = $OriginalZip.Trim('"')
if (-not (Test-Path -LiteralPath $OriginalZip -PathType Leaf)) { throw 'No se encuentra el ZIP original.' }
$expected = '2d5cd6d45bf74b938fea3a0ea46d7d7e2ee812703009c3d20a56d4f846c344c5'
if ((Get-FileHash -Algorithm SHA256 -LiteralPath $OriginalZip).Hash.ToLowerInvariant() -ne $expected) { throw 'El ZIP original no coincide con la revision prevista. No se aplicaron cambios.' }
$work = Join-Path $root 'fuente'
$project = Join-Path $work 'BitChord-PC-Official-rust-2.0'
# Avoid overwriting an existing working tree without consent.
if (Test-Path -LiteralPath $work) { throw 'La carpeta fuente ya existe. Renombrala o usa el proyecto ya preparado; no se sobrescribira.' }
New-Item -ItemType Directory -Path $work | Out-Null
Expand-Archive -LiteralPath $OriginalZip -DestinationPath $work
$overlay = Join-Path $root 'cambios'
Get-ChildItem -LiteralPath $overlay -File -Recurse | ForEach-Object {
    $relative = $_.FullName.Substring($overlay.Length + 1)
    $dest = Join-Path $project $relative
    New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
}
# Prevent accidental publication through upstream release workflows when using this fork.
$workflow = Join-Path $project '.github\workflows'
if (Test-Path -LiteralPath $workflow) { Rename-Item -LiteralPath $workflow -NewName 'workflows-upstream-disabled' }
Copy-Item -LiteralPath (Join-Path $root 'AURALIS.md') -Destination $project
Write-Host "Fuente preparada: $project"
if ($SoloPreparar) { return }
& (Join-Path $root 'CREAR-EXE.ps1') -Project $project
