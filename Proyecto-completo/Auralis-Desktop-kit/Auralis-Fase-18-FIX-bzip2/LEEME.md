# Auralis - Fase 18 FIX bzip2 / Kokoro

## Que corrige

Windows 10 puede mostrar:
`tar.exe: Can't initialize filter; unable to run program "bzip2 -d"`

El script anterior usaba `tar.exe` para abrir los archivos `.tar.bz2` de
sherpa-onnx y Kokoro. Este parche utiliza un extractor 7-Zip **portable**
descargado de la publicacion oficial 26.06, sin instalar 7-Zip en Windows.
Los usuarios finales de Auralis no necesitan este extractor.

El parche conserva la correccion anterior de llama.cpp.
No vuelve a descargar Qwen, llama.cpp ni otros archivos completos que ya
estan en `Auralis-Cache-FASE18`.

## Antes de ejecutar

- Cierra Auralis desde la bandeja > Salir.
- Extrae esta carpeta junto a `Auralis-Fase-18-DJ-Todo-Incluido`.
- Revisa el PowerShell antes de ejecutarlo.

## Comando (PowerShell desde Auralis-Desktop-kit)

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
Unblock-File .\Auralis-Fase-18-FIX-bzip2\*.ps1
.\Auralis-Fase-18-FIX-bzip2\REPARAR-Y-REINTENTAR-FASE18.ps1
```

## Que hace

1. Respalda el preparador actual de Fase 18.
2. Copia el preparador corregido.
3. Vuelve a ejecutar el instalador de Fase 18. Este crea backups y
   restaura codigo y ejecutables si falla otra etapa.
4. Descarga solo lo que falte: 7zr.exe y 7-Zip Extra oficiales.
5. Extrae sherpa-onnx y Kokoro sin `tar.exe`.
6. Valida la sintetizacion de voz antes de distribuir el instalador.

## Origen oficial de herramientas

- 7-Zip: https://www.7-zip.org/download.html
- 7-Zip Extra 26.06: https://github.com/ip7z/7zip/releases/download/26.06/7z2606-extra.7z
- 7zr oficial: https://github.com/ip7z/7zip/releases/download/26.06/7zr.exe
- sherpa-onnx: https://github.com/k2-fsa/sherpa-onnx/releases

**Aviso:** no se ha compilado ni ejecutado en Windows desde este entorno.
La voz y los modelos se prueban de forma local en tu equipo durante la instalacion.
