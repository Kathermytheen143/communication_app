@echo off
setlocal

echo ============================================
echo   Private Connect - Stopping Local Server
echo ============================================

where docker >nul 2>nul
if %errorlevel% neq 0 (
    echo [ERROR] Docker is not installed or not in PATH.
    exit /b 1
)

docker compose --profile tunnel down
if %errorlevel% neq 0 (
    echo [ERROR] Failed to stop containers.
    exit /b 1
)

echo [SUCCESS] Private Connect server stack stopped.
endlocal
