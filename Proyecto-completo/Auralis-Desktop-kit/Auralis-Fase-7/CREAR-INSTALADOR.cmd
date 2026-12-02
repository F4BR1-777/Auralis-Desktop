@echo off
setlocal EnableExtensions
chcp 65001 >nul
set "HERE=%~dp0"
set "PORTABLE=%HERE%..\Auralis-Portable"
set "OUTPUT=%HERE%..\Auralis-Instalador\Auralis-Setup-3.0.0.exe"
echo.
echo ======================================================
echo   AURALIS 3.0 - GENERADOR DE INSTALADOR PARA WINDOWS
 echo ======================================================
echo.
if not exist "%PORTABLE%\auralis.exe" (
  echo ERROR: No se encuentra Auralis-Portable\auralis.exe
  echo Coloca esta carpeta Auralis-Fase-7 dentro de Auralis-Desktop-kit.
  goto :failure
)
if not exist "%PORTABLE%\WebView2Loader.dll" (
  echo ERROR: Falta WebView2Loader.dll junto a auralis.exe
  echo Busca el archivo en la carpeta del ejecutable compilado.
  goto :failure
)
if not exist "%HERE%..\LICENSE-GPL-3.0.txt" (
  echo ERROR: Falta LICENSE-GPL-3.0.txt en la carpeta principal.
  goto :failure
)
if not exist "%HERE%..\AURALIS.md" (
  echo ERROR: Falta AURALIS.md en la carpeta principal.
  goto :failure
)
set "ISCC="
for %%I in ("%ProgramFiles(x86)%\Inno Setup 7\ISCC.exe" "%ProgramFiles%\Inno Setup 7\ISCC.exe" "%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe" "%ProgramFiles%\Inno Setup 6\ISCC.exe") do (
  if not defined ISCC if exist "%%~I" set "ISCC=%%~I"
)
if not defined ISCC (
  for /f "delims=" %%I in ('where ISCC.exe 2^>nul') do (
    if not defined ISCC set "ISCC=%%I"
  )
)
if not defined ISCC (
  echo ERROR: No se encontro Inno Setup 6 o 7.
  echo Instalalo desde la pagina oficial: https://jrsoftware.org/isdl.php
  echo Luego vuelve a abrir este archivo. No necesitas recompilar Rust.
  goto :failure
)
echo Ejecutable encontrado: "%PORTABLE%\auralis.exe"
echo Inno Setup encontrado: "%ISCC%"
echo.
echo Generando instalador. No se modificara tu EXE portable.
"%ISCC%" "%HERE%Auralis.iss"
if errorlevel 1 (
  echo.
  echo ERROR: Inno Setup no pudo crear el instalador.
  goto :failure
)
if not exist "%OUTPUT%" (
  echo.
  echo ERROR: El compilador termino pero no se encontro el instalador esperado.
  goto :failure
)
echo.
echo ======================================================
echo  INSTALADOR CREADO CORRECTAMENTE
 echo ======================================================
echo Ruta: %OUTPUT%
echo.
start "" "%HERE%..\Auralis-Instalador"
pause
exit /b 0

:failure
echo.
echo No se instalo ni modifico Auralis. Corrige el detalle y repite.
pause
exit /b 1
