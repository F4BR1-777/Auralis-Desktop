# Auralis - Fase 18 FIX: salida de 7-Zip

## Error corregido

PowerShell 5.1 captura texto que un programa escribe en stdout. El script `Get-Portable-7za` invocaba al descompresor sin silenciar su salida y devolvia una mezcla de informes de 7-Zip y la ruta de `7za.exe`. Eso ocasionaba `The term '7-Zip (r) ... 7za.exe' is not recognized`.

Este parche agrega `| Out-Null` a las tres invocaciones de 7-Zip. Asi, `Get-Portable-7za` devuelve **solo** la ruta del ejecutable. El codigo sigue comprobando `$LASTEXITCODE` despues de cada operacion.

El parche conserva la correccion de `llama.cpp`, los modelos ya descargados y los otros archivos de Fase 18. Hace respaldo del preparador actual antes de editarlo.

## Instalacion

1. Cierra Auralis (incluido el icono de la bandeja).
2. Descomprime `Auralis-Fase-18-FIX-7Zip-Salida` dentro de `Auralis-Desktop-kit`, junto a `Auralis-Fase-18-DJ-Todo-Incluido`.
3. En PowerShell, desde la carpeta `Auralis-Desktop-kit`, revisa el archivo:

```powershell
Get-Content .\Auralis-Fase-18-FIX-7Zip-Salida\REPARAR-Y-REINTENTAR-FASE18.ps1
```

4. Ejecútalo:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
Unblock-File .\Auralis-Fase-18-FIX-7Zip-Salida\REPARAR-Y-REINTENTAR-FASE18.ps1
.\Auralis-Fase-18-FIX-7Zip-Salida\REPARAR-Y-REINTENTAR-FASE18.ps1
```

El proceso volvera a compilar Rust y preparar los modelos si la fase previa restauro los archivos al fallar. Puede reutilizar lo descargado en `Auralis-Cache-FASE18`.

**No se ha ejecutado la compilacion Windows ni probado la voz en este entorno.**
