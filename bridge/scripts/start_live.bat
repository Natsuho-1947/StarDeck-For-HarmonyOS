@echo off
setlocal
chcp 65001 >nul
set "PYTHONUTF8=1"
cd /d "%~dp0\.."

echo ========================================================
echo   StarDeck For HarmonyOS - Windows Live Bridge
echo ========================================================
echo.

if not exist ".venv\Scripts\python.exe" (
    echo [1/3] Creating Python virtual environment...
    python -m venv .venv
    if errorlevel 1 (
        echo [ERROR] Failed to create venv. Install Python 3.12 and check "Add Python to PATH".
        pause
        exit /b 1
    )
)

set "VENV_PY=.venv\Scripts\python.exe"
echo [2/3] Checking Python dependencies...
"%VENV_PY%" -m pip install -q -r requirements.txt
if errorlevel 1 (
    echo [ERROR] pip install failed. Check network or Python version - 3.12 recommended.
    pause
    exit /b 1
)

if not exist "proto\generated\sc\game\telemetry\v1\api_pb2_grpc.py" (
    echo [!] gRPC stubs not found. Running compile_proto.bat ...
    call "scripts\compile_proto.bat" --nopause
    if errorlevel 1 (
        echo [ERROR] Cannot start bridge without compiled proto stubs.
        pause
        exit /b 1
    )
)

set "SC_PASS="
set /p SC_PASS="Enter Star Citizen Telemetry Passphrase (Options - Comms): "
if "%SC_PASS%"=="" (
    echo [ERROR] Passphrase cannot be empty.
    pause
    exit /b 1
)

echo.
echo [3/3] Tip: If your device cannot connect, run once in Admin PowerShell:
echo   netsh advfirewall firewall add rule name="StarDeck Bridge" dir=in action=allow protocol=TCP localport=29430
echo.

"%VENV_PY%" server.py --mode grpc --passphrase "%SC_PASS%" --host 0.0.0.0 --port 29430 --hz 10
pause
exit /b 0
