@echo off
setlocal
chcp 65001 >nul
set "PYTHONUTF8=1"
cd /d "%~dp0\.."

if not exist ".venv\Scripts\python.exe" (
    echo [StarDeck] Creating virtual environment...
    python -m venv .venv
    if errorlevel 1 (
        echo [ERROR] Failed to create venv. Install Python 3.12 and check "Add Python to PATH".
        pause
        exit /b 1
    )
)

set "VENV_PY=.venv\Scripts\python.exe"
"%VENV_PY%" -m pip install -q -r requirements.txt
if errorlevel 1 (
    echo [ERROR] pip install failed.
    pause
    exit /b 1
)

echo [StarDeck] Starting Mock Bridge on ws://0.0.0.0:29430/ws ...
"%VENV_PY%" server.py --mock --host 0.0.0.0 --port 29430 --hz 10
pause
exit /b 0
