@echo off
setlocal
chcp 65001 >nul
set "PYTHONUTF8=1"
cd /d "%~dp0\.."

set "NO_PAUSE=0"
if /i "%~1"=="--nopause" set "NO_PAUSE=1"

echo [StarDeck] Checking Python virtual environment...
if not exist ".venv\Scripts\python.exe" (
    python -m venv .venv
    if errorlevel 1 (
        echo [ERROR] Failed to create venv. Install Python 3.12 and check "Add Python to PATH".
        if "%NO_PAUSE%"=="0" pause
        exit /b 1
    )
)

set "VENV_PY=.venv\Scripts\python.exe"
echo [StarDeck] Installing Python dependencies...
"%VENV_PY%" -m pip install -q -r requirements.txt
if errorlevel 1 (
    echo [ERROR] pip install failed. Check network or Python version - 3.12 recommended.
    if "%NO_PAUSE%"=="0" pause
    exit /b 1
)

set "PROTO_SRC=proto\sc\game\telemetry\v1"
set "PROTO_OUT=proto\generated"
if not exist "%PROTO_SRC%" mkdir "%PROTO_SRC%"
if not exist "%PROTO_OUT%" mkdir "%PROTO_OUT%"

if not exist "%PROTO_SRC%\api.proto" (
    echo [StarDeck] Downloading api.proto from cig-oss/starcitizen-sdk...
    curl -fsSL --retry 2 "https://raw.githubusercontent.com/cig-oss/starcitizen-sdk/main/crates/sc-telemetry-proto/proto/sc/game/telemetry/v1/api.proto" -o "%PROTO_SRC%\api.proto"
    if errorlevel 1 (
        del /q "%PROTO_SRC%\api.proto" 2>nul
        echo [ERROR] Failed to download api.proto. Check network/proxy or place it manually in %PROTO_SRC%\
        if "%NO_PAUSE%"=="0" pause
        exit /b 1
    )
)

if not exist "%PROTO_SRC%\types.proto" (
    echo [StarDeck] Downloading types.proto from cig-oss/starcitizen-sdk...
    curl -fsSL --retry 2 "https://raw.githubusercontent.com/cig-oss/starcitizen-sdk/main/crates/sc-telemetry-proto/proto/sc/game/telemetry/v1/types.proto" -o "%PROTO_SRC%\types.proto"
    if errorlevel 1 (
        del /q "%PROTO_SRC%\types.proto" 2>nul
        echo [ERROR] Failed to download types.proto. Check network/proxy or place it manually in %PROTO_SRC%\
        if "%NO_PAUSE%"=="0" pause
        exit /b 1
    )
)

echo [StarDeck] Compiling Python gRPC stubs...
"%VENV_PY%" -m grpc_tools.protoc -I proto --python_out=%PROTO_OUT% --grpc_python_out=%PROTO_OUT% %PROTO_SRC%\types.proto %PROTO_SRC%\api.proto
if errorlevel 1 (
    echo [ERROR] Proto compilation failed.
    if "%NO_PAUSE%"=="0" pause
    exit /b 1
)

echo [OK] Proto compiled successfully to %PROTO_OUT%
if "%NO_PAUSE%"=="0" pause
exit /b 0
