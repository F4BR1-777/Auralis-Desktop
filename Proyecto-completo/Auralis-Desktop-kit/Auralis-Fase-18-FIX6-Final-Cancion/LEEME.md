# Auralis Fase 18 - FIX6: fin real de canción

## Qué pasó
El FIX5 reconoce dj.rs, pero buscaba dos líneas exactas en responses.rs. En ciertas versiones esa búsqueda devuelve 0 coincidencias. FIX6 busca el único bucle de eventos de audio e inserta una llamada **solo si no existe ya**.

## Seguridad
- No se altera ningún archivo Rust hasta pasar las validaciones del instalador.
- Se verifica SHA256 del instalador FIX5 y del parche FIX6; cualquier otra versión se detiene.
- Se guardan respaldos antes de instalar y se revierten fuentes/EXEs si falla la compilación.
- Se conservan los modelos y caché: llama.cpp, Qwen y Kokoro.
- Solo se cuentan eventos de fin de pista naturales, excluyendo Repeat One y reproducción gestionada por Jam.
- No se garantiza que compile hasta ejecutar Cargo en Windows.

## Uso
1. Descomprime **Auralis-Fase-18-FIX6-Final-Cancion** en la carpeta **Auralis-Desktop-kit**.
2. Cierra por completo Auralis, incluida la bandeja del sistema.
3. Abre PowerShell y ejecuta **solo los comandos**, nunca los resultados de consola:

```powershell
cd "$HOME\Desktop\Auralis-Desktop-kit"
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned -Force
Unblock-File .\Auralis-Fase-18-FIX6-Final-Cancion\REPARAR-Y-REINTENTAR-FASE18.ps1
.\Auralis-Fase-18-FIX6-Final-Cancion\REPARAR-Y-REINTENTAR-FASE18.ps1
```

Si sale "No se encontro un bucle unico", ejecuta `DIAGNOSTICO-FIX6.ps1` y comparte la salida; no intentes forzar cambios manualmente.
