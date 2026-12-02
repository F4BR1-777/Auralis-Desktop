# Auralis Fase 18 — FIX 4, prueba de Kokoro

## Problema

`parse-options.cc:Read:374` es un mensaje que sherpa-onnx escribe al canal de diagnostico `stderr`. En Windows PowerShell 5.1, el preparador anterior mezclaba `2>&1` con `$ErrorActionPreference = 'Stop'`, lo que podia abortar el script **antes** de comprobar si el programa realmente produjo audio.

## Correccion

- La prueba de voz captura `stdout` y `stderr` en archivos de registro independientes.
- Durante **solo** esa llamada al ejecutable, evita que PowerShell 5.1 termine por la salida de diagnostico.
- Comprueba el codigo de salida del programa y que el WAV exista, tenga contenido y contenga las cabeceras `RIFF` y `WAVE`.
- Si falla la sintetizacion, muestra el log real para diagnosticar sin adivinar.
- Mantiene en caché Qwen, llama.cpp, sherpa-onnx, Kokoro y 7-Zip; no solicita instalaciones nuevas.
- Ejecuta PRIMERO el preparador sin recompilar Rust, y solo si la prueba funciona inicia el instalador principal.
- Hace respaldo del script antes de editarlo. Compatible con Windows PowerShell 5.1.

## Pasos

1. Cierra Auralis completamente, incluido icono de bandeja.
2. Extrae `Auralis-Fase-18-FIX4-Kokoro-PowerShell` dentro de `Auralis-Desktop-kit`, junto a `Auralis-Fase-18-DJ-Todo-Incluido`.
3. Abre PowerShell y revisa el parche:

```powershell
cd "$HOME\Desktop\Auralis-Desktop-kit"
Get-Content .\Auralis-Fase-18-FIX4-Kokoro-PowerShell\REPARAR-Y-REINTENTAR-FASE18.ps1
```

4. Ejecuta:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
Unblock-File .\Auralis-Fase-18-FIX4-Kokoro-PowerShell\REPARAR-Y-REINTENTAR-FASE18.ps1
.\Auralis-Fase-18-FIX4-Kokoro-PowerShell\REPARAR-Y-REINTENTAR-FASE18.ps1
```

Si todo funciona, abre `Auralis-Cache-FASE18\Auralis-Prueba-voz.wav` para escuchar la voz.

**Nota:** Este parche ha sido verificado estructuralmente pero NO se ha ejecutado sobre Windows ni se ha escuchado el modelo Kokoro en este entorno. En caso de que Kokoro falle de verdad, mira `Auralis-Cache-FASE18\Auralis-Kokoro-prueba-stderr.log`.
