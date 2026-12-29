@echo off
setlocal
set "PYTHONUTF8=1"
cd /d "%~dp0\.."

if not exist ".venv\Scripts\python.exe" (
    echo [ERROR] Virtual environment not found. Run scripts\build_windows.bat first.
    pause
    exit /b 1
)

echo [StarDeck] Launching StarDeck Bridge...
start "" ".venv\Scripts\pythonw.exe" gui_app.py
exit /b 0
