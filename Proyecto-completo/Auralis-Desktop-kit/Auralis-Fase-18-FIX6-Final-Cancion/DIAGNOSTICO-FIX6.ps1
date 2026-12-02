# Solo lectura; util si el instalador no reconoce el bucle de eventos de audio.
$ErrorActionPreference = 'Stop'
$kit = Split-Path -Parent $PSScriptRoot
$p = Join-Path $kit 'fuente\BitChord-PC-Official-rust-2.0\src\ui\responses.rs'
if (!(Test-Path -LiteralPath $p)) { throw "No existe $p" }
$lines = Get-Content -LiteralPath $p -Encoding UTF8
Write-Host 'Coincidencias relacionadas con eventos de audio:' -ForegroundColor Cyan
$found = $false
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match 'audio_rx|AudioEvent::Finished|note_completed|match ev') {
        $found = $true
        $start = [Math]::Max(0,$i-2)
        $end = [Math]::Min($lines.Count-1,$i+4)
        Write-Host ("--- Lineas {0}-{1} ---" -f ($start+1),($end+1))
        for ($j=$start;$j -le $end;$j++) { '{0,5}: {1}' -f ($j+1),$lines[$j] }
    }
}
if (!$found) { Write-Warning 'No se encontraron eventos de audio con estos nombres.' }
Write-Host 'Este diagnostico NO modifica archivos ni ejecuta compilaciones.' -ForegroundColor Green
