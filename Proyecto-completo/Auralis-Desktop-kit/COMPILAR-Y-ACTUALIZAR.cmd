@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
set "ROOT=%~dp0"
set "SOURCE=%ROOT%fuente\BitChord-PC-Official-rust-2.0"
set "PORTABLE=%ROOT%Auralis-Portable\auralis.exe"
set "INSTALLED=%LOCALAPPDATA%\Programs\Auralis\auralis.exe"
set "BUILT=%SOURCE%\target\x86_64-pc-windows-msvc\release\auralis.exe"

echo ======================================
echo  AURALIS - COMPILAR Y ACTUALIZAR PC
 echo ======================================
echo.
if not exist "%SOURCE%\Cargo.toml" (
  echo ERROR: No se encuentra el codigo de Auralis.
  echo Coloca este CMD en la carpeta Auralis-Desktop-kit.
  pause
  exit /b 1
)
if not exist "%PORTABLE%" (
  echo ERROR: No existe el ejecutable portable: %PORTABLE%
  pause
  exit /b 1
)
where cargo >nul 2>&1
if errorlevel 1 (
  echo ERROR: No se encuentra Cargo. Comprueba la instalacion de Rust.
  pause
  exit /b 1
)
tasklist /FI "IMAGENAME eq auralis.exe" /NH 2>nul | find /I "auralis.exe" >nul
if not errorlevel 1 (
  echo ERROR: Cierra Auralis, tambien desde la bandeja del sistema.
  pause
  exit /b 1
)

echo [1/4] Compilando el proyecto...
pushd "%SOURCE%"
if errorlevel 1 (
  echo ERROR: No se pudo abrir la carpeta del proyecto.
  pause
  exit /b 1
)
cargo build --release --locked --target x86_64-pc-windows-msvc
if errorlevel 1 (
  popd
  echo ERROR: La compilacion fallo. No se cambiaron los ejecutables.
  pause
  exit /b 1
)
popd
if not exist "%BUILT%" (
  echo ERROR: Compilacion terminada pero no se encontro auralis.exe.
  pause
  exit /b 1
)

echo [2/4] Creando copias de seguridad...
copy /Y "%PORTABLE%" "%PORTABLE%.bak" >nul
if errorlevel 1 (
  echo ERROR: No se pudo respaldar la version portable. No se actualizo nada.
  pause
  exit /b 1
)
if exist "%INSTALLED%" (
  copy /Y "%INSTALLED%" "%INSTALLED%.bak" >nul
  if errorlevel 1 (
    echo ERROR: No se pudo respaldar la instalacion. No se actualizo nada.
    pause
    exit /b 1
  )
)

echo [3/4] Actualizando ejecutable portable...
copy /Y "%BUILT%" "%PORTABLE%" >nul
if errorlevel 1 (
  echo ERROR: No se pudo actualizar portable; restaurando respaldo...
  copy /Y "%PORTABLE%.bak" "%PORTABLE%" >nul
  pause
  exit /b 1
)

echo [4/4] Actualizando acceso directo del escritorio...
if exist "%INSTALLED%" (
  copy /Y "%BUILT%" "%INSTALLED%" >nul
  if errorlevel 1 (
    echo ERROR: No se pudo actualizar la instalacion; restaurando respaldos...
    copy /Y "%INSTALLED%.bak" "%INSTALLED%" >nul
    copy /Y "%PORTABLE%.bak" "%PORTABLE%" >nul
    pause
    exit /b 1
  )
  echo Exito: la version del escritorio fue actualizada.
) else (
  echo Aviso: no existe instalacion en AppData; se actualizo solo portable.
)
echo.
echo LISTO: Auralis esta actualizado.
echo Portable: %PORTABLE%
echo Instalado: %INSTALLED%
echo Se guardaron respaldos .exe.bak.
pause
exit /b 0
