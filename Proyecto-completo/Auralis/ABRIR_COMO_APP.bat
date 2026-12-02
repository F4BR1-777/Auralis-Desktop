@echo off
cd /d "%~dp0"
where node >nul 2>nul
if errorlevel 1 (
 echo Instala Node.js LTS desde https://nodejs.org/
 pause
 exit /b 1
)
start "Auralis - servidor local" cmd /k node server.mjs --no-open
timeout /t 2 /nobreak >nul
set "EDGE=%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
if not exist "%EDGE%" set "EDGE=%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"
if exist "%EDGE%" (
 start "" "%EDGE%" --app=http://127.0.0.1:5178/
) else (
 start "" http://127.0.0.1:5178/
)
