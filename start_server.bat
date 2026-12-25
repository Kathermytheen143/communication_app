@echo off
setlocal enabledelayedexpansion

echo ============================================
echo   Private Connect - Starting Local Server
echo ============================================

if not exist ".env" (
    echo [INFO] .env not found. Copying from .env.example...
    copy ".env.example" ".env" >nul
    echo [WARN] Please edit .env to set strong secrets before exposing publicly.
)

where docker >nul 2>nul
if %errorlevel% neq 0 (
    echo [ERROR] Docker Desktop is not installed or not in PATH.
    echo Please install Docker Desktop for Windows and start it first.
    exit /b 1
)

docker info >nul 2>nul
if %errorlevel% neq 0 (
    echo [ERROR] Docker daemon is not running. Please start Docker Desktop.
    exit /b 1
)

echo [INFO] Building and starting FastAPI, LiveKit, and coturn containers...
docker compose up -d --build
if %errorlevel% neq 0 (
    echo [ERROR] Failed to start containers.
    exit /b 1
)

echo.
echo [SUCCESS] Private Connect server stack is running!
echo   - FastAPI Backend:  http://localhost:8000/health
echo   - API Docs:         http://localhost:8000/docs
echo   - LiveKit WS:       ws://localhost:7880
echo   - coturn STUN/TURN: port 3478 (UDP/TCP), 443/5349 (TLS)
echo.
echo To view logs: docker compose logs -f
endlocal
