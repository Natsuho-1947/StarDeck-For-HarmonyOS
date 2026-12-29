@echo off
setlocal
set "PYTHONUTF8=1"
cd /d "%~dp0\.."

echo [StarDeck] Checking Python virtual environment...
if not exist ".venv\Scripts\python.exe" (
    python -m venv .venv
    if errorlevel 1 (
        echo [ERROR] Failed to create venv. Install Python 3.12 and check "Add Python to PATH".
        pause
        exit /b 1
    )
)

set "VENV_PY=.venv\Scripts\python.exe"
echo [StarDeck] Installing dependencies and PyInstaller...
"%VENV_PY%" -m pip install -q -r requirements.txt pyinstaller
if errorlevel 1 (
    echo [ERROR] pip install failed. Check network or Python version - 3.12 recommended.
    pause
    exit /b 1
)

if not exist "proto\generated\sc\game\telemetry\v1\api_pb2_grpc.py" (
    call "scripts\compile_proto.bat" --nopause
    if errorlevel 1 (
        echo [ERROR] Build aborted because proto compilation failed.
        pause
        exit /b 1
    )
)

echo [StarDeck] Building windowless GUI dist\stardeck-bridge.exe ...
"%VENV_PY%" -m PyInstaller --noconfirm --onefile --noconsole --name stardeck-bridge --icon "gui\stardeck.ico" --paths . --paths proto\generated --add-data "gui;gui" --hidden-import sc.game.telemetry.v1.api_pb2 --hidden-import sc.game.telemetry.v1.api_pb2_grpc --hidden-import sc.game.telemetry.v1.types_pb2 --hidden-import keyring.backends.Windows --hidden-import pystray._win32 gui_app.py
if errorlevel 1 (
    echo [ERROR] PyInstaller failed.
    pause
    exit /b 1
)

echo [OK] Generated GUI EXE: dist\stardeck-bridge.exe
pause
exit /b 0
