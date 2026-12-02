# Auralis Fase 18 — FIX 5 (codigo DJ ya actualizado)

## Que ocurrio
FIX 4 confirmo que Kokoro genera el WAV y que los motores locales se copian.
El instalador antiguo solo reconocia el SHA-256 de Fase 17, aunque el codigo
actual era exactamente el dj.rs oficial de la Fase 18. No es un error de compilacion.

## Que cambia
- Admite solo dos SHA-256 conocidos: Fase 17 y Fase 18. **No acepta versiones desconocidas.**
- Detecta el enganche `note_completed()` en `responses.rs` si ya fue incorporado y evita duplicarlo.
- Detecta si el texto de IA en `pages.rs` ya se actualizo y evita duplicarlo.
- Preserva los cambios de paginas/relaciones ajenos al DJ, hace copia de seguridad del script
  y conserva la copia de seguridad y restauracion originales de Fase 18.
- Conserva la descarga de Qwen, llama.cpp y Kokoro. Puede regenerar el WAV durante la validacion.

## Instalacion
1. Descomprime `Auralis-Fase-18-FIX5-Codigo-DJ` dentro de `Auralis-Desktop-kit`.
2. Cierra Auralis incluso en la bandeja de Windows.
3. En PowerShell, ejecuta:

```powershell
cd "$HOME\Desktop\Auralis-Desktop-kit"
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
Get-Content .\Auralis-Fase-18-FIX5-Codigo-DJ\REPARAR-Y-REINTENTAR-FASE18.ps1
Unblock-File .\Auralis-Fase-18-FIX5-Codigo-DJ\REPARAR-Y-REINTENTAR-FASE18.ps1
.\Auralis-Fase-18-FIX5-Codigo-DJ\REPARAR-Y-REINTENTAR-FASE18.ps1
```

El instalador original se respalda. Si los archivos DJ, pages.rs, responses.rs,
playback.rs, o mod.rs son de una version desconocida, la actualizacion se detendra
sin reescribirlos. Si Cargo falla, APLICAR-FASE18 restaura Rust y los EXE respaldados.

## Resultado esperado
`Fase 18 aplicada` y `Fase 18 terminada`. La salida confirmada de FIX4 fue:
`Auralis-Cache-FASE18\Auralis-Prueba-voz.wav`.

Solo tras probar comentarios, voz y los cambios naturales de canciones se debe
crear y publicar el instalador definitivo. No se ha compilado el codigo Rust en
Windows desde este entorno.
