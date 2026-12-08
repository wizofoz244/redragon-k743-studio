@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0server.ps1" -WebRoot "%~dp0web"
if errorlevel 1 (
    echo.
    echo [ERROR] Failed to start Redragon K743 Studio local server.
    pause
)
