@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PREPARAR-VG2.ps1" %*
if errorlevel 1 (
 echo.
 echo NO SE COMPLETO LA PREPARACION.
 pause
 exit /b 1
)
echo.
echo Preparacion terminada.
pause
