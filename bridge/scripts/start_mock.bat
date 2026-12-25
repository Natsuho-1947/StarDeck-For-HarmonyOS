@echo off
setlocal
cd /d "%~dp0\.."

if not exist ".venv\Scripts\python.exe" (
    echo [StarDeck] Creating virtual environment...
    python -m venv .venv
)

call ".venv\Scripts\activate.bat"
pip install -q -r requirements.txt
echo [StarDeck] Starting Mock Bridge on ws://0.0.0.0:29430/ws ...
python server.py --mock --host 0.0.0.0 --port 29430 --hz 10
pause
