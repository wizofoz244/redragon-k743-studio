@echo off
setlocal
cd /d "%~dp0"

py -3 --version >nul 2>nul
if %errorlevel%==0 (
    echo Starting Redragon K743 Studio via Python ^(loopback-only^)...
    py -3 "%~dp0server.py" --port 8743 --dir "%~dp0web" --open
    goto :done
)

python --version >nul 2>nul
if %errorlevel%==0 (
    echo Starting Redragon K743 Studio via Python ^(loopback-only^)...
    python "%~dp0server.py" --port 8743 --dir "%~dp0web" --open
    goto :done
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0server.ps1" -WebRoot "%~dp0web"
:done
if errorlevel 1 (
    echo.
    echo [ERROR] Failed to start Redragon K743 Studio local server.
    pause
)
