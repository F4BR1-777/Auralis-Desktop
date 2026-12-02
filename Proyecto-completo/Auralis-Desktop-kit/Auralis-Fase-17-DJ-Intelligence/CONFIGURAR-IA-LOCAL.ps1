# Preparar el modelo de IA local para Auralis DJ. Requiere Ollama instalado.
# Ejecutar expresamente solo cuando desees descargar aprox. 986 MB.
$ErrorActionPreference = 'Stop'
$ollama = Get-Command ollama -ErrorAction SilentlyContinue
if (!$ollama) {
    Write-Host 'Ollama no aparece en PATH. Instala desde https://ollama.com/download y abre una nueva PowerShell.' -ForegroundColor Yellow
    throw 'Falta Ollama. No se descargaron modelos.'
}
Write-Host 'Descargando qwen2.5:1.5b desde el catalogo oficial de Ollama...' -ForegroundColor Cyan
& ollama pull qwen2.5:1.5b
if ($LASTEXITCODE -ne 0) { throw "La descarga fallo (codigo $LASTEXITCODE)." }
Write-Host 'Modelo descargado. Probando el servicio local...' -ForegroundColor Cyan
try {
    $body = @{ model = 'qwen2.5:1.5b'; prompt = 'Responde exactamente: IA local lista'; stream = $false; options = @{ num_predict = 24 } } | ConvertTo-Json -Depth 4
    $result = Invoke-RestMethod -Uri 'http://127.0.0.1:11434/api/generate' -Method Post -Body $body -ContentType 'application/json; charset=utf-8' -TimeoutSec 90
    Write-Host "Respuesta: $($result.response)" -ForegroundColor Green
    Write-Host 'Auralis DJ puede usar esta IA local.' -ForegroundColor Green
} catch {
    Write-Warning 'El modelo esta descargado, pero el servidor local de Ollama no responde. Abre la aplicacion Ollama o ejecuta: ollama serve'
}
