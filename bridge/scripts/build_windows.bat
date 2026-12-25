@echo off
setlocal
cd /d "%~dp0\.."

if not exist ".venv\Scripts\python.exe" (
    echo [StarDeck] Creating virtual environment...
    python -m venv .venv
)

call ".venv\Scripts\activate.bat"
pip install -q -r requirements.txt pyinstaller
pyinstaller --onefile --name stardeck-bridge server.py
echo [StarDeck] Built dist\stardeck-bridge.exe
pause
