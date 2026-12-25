@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0\.."

echo ========================================================
echo   StarDeck For HarmonyOS — Windows 实机桥接器
echo ========================================================
echo.

if not exist ".venv\Scripts\python.exe" (
    echo [1/3] 创建 Python 虚拟环境...
    python -m venv .venv
)
call ".venv\Scripts\activate.bat"
echo [2/3] 检查依赖...
pip install -q -r requirements.txt

if not exist "proto\generated\sc\game\telemetry\v1\api_pb2_grpc.py" (
    echo [!] 未检测到已编译的 gRPC Stub，正在自动调用 compile_proto.bat...
    call scripts\compile_proto.bat
)

set /p SC_PASS="请输入星际公民 Options - Comms 里的 Telemetry Passphrase 口令: "
if "%SC_PASS%"=="" (
    echo [ERROR] 口令不能为空！
    pause
    exit /b 1
)

echo.
echo [3/3] 提示: 若 FoldS 连不上，请以管理员身份执行一次防火墙放行:
echo   netsh advfirewall firewall add rule name="StarDeck Bridge" dir=in action=allow protocol=TCP localport=29430
echo.

python server.py --mode grpc --passphrase "%SC_PASS%" --host 0.0.0.0 --port 29430 --hz 10
pause
