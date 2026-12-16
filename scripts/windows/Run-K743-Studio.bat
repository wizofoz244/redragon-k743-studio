@echo off
setlocal
cd /d "%~dp0"

py -3 --version >nul 2>nul
if %errorlevel%==0 (
    echo Starting Redragon K743 Studio via Python on http://localhost:8743/ ...
    start "" "http://localhost:8743/"
    py -3 "%~dp0server.py" --port 8743 --dir "%~dp0web"
    goto :done
)

python --version >nul 2>nul
if %errorlevel%==0 (
    echo Starting Redragon K743 Studio via Python on http://localhost:8743/ ...
    start "" "http://localhost:8743/"
    python "%~dp0server.py" --port 8743 --dir "%~dp0web"
    goto :done
)

where npx >nul 2>nul
if %errorlevel%==0 (
    echo Starting Redragon K743 Studio via Node on http://localhost:8743/ ...
    start "" "http://localhost:8743/"
    call npx serve -l 8743 "%~dp0web"
    goto :done
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0server.ps1" -WebRoot "%~dp0web"
:done
if errorlevel 1 (
    echo.
    echo [ERROR] Failed to start Redragon K743 Studio local server.
    pause
)
