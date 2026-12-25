@echo off
setlocal

echo ========================================================
echo   Private Connect - Local Backend + Cloudflared Tunnel
echo ========================================================

cd /d "%~dp0"

if not exist "backend\.venv\Scripts\python.exe" (
    echo [ERROR] Python virtual environment not found at backend\.venv
    pause
    exit /b 1
)

where cloudflared >nul 2>nul
if %errorlevel% neq 0 (
    if exist "C:\Program Files (x86)\cloudflared\cloudflared.exe" (
        set "PATH=%PATH%;C:\Program Files (x86)\cloudflared"
    ) else (
        echo [ERROR] cloudflared.exe not found. Please install cloudflared first.
        pause
        exit /b 1
    )
)

echo [1/2] Starting FastAPI Backend on http://localhost:8000 ...
start "Private Connect Backend" cmd /k "cd /d "%~dp0backend" && .venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000"

timeout /t 3 /nobreak >nul

echo [2/2] Starting Cloudflared Quick Tunnel...
echo.
echo ========================================================
echo   Copy the https://....trycloudflare.com URL below
echo   and paste it into the App's Server Settings!
echo ========================================================
echo.

cloudflared tunnel --url http://localhost:8000
endlocal
