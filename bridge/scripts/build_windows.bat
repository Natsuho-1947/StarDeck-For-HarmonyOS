@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0\.."

if not exist ".venv\Scripts\python.exe" (
    echo [StarDeck] Creating virtual environment...
    python -m venv .venv
)
call ".venv\Scripts\activate.bat"
pip install -q -r requirements.txt pyinstaller

if not exist "proto\generated\sc\game\telemetry\v1\api_pb2_grpc.py" (
    call scripts\compile_proto.bat
)

pyinstaller --onefile --name stardeck-bridge --paths proto\generated --hidden-import sc.game.telemetry.v1.api_pb2 --hidden-import sc.game.telemetry.v1.api_pb2_grpc --hidden-import sc.game.telemetry.v1.types_pb2 server.py
echo [OK] 已生成单文件可执行程序: dist\stardeck-bridge.exe
pause
