@echo off
cd /d "%~dp0"
where node >nul 2>nul
if errorlevel 1 (
 echo Se necesita Node.js 22 o posterior. Instala Node.js LTS desde https://nodejs.org/ y vuelve a ejecutar.
 pause
 exit /b 1
)
node server.mjs
pause
