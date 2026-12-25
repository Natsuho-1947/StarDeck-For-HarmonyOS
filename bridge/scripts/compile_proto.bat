@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0\.."

echo [StarDeck] 正在检查 Python 虚拟环境...
if not exist ".venv\Scripts\python.exe" (
    python -m venv .venv
)
call ".venv\Scripts\activate.bat"
pip install -q -r requirements.txt

set "PROTO_SRC=proto\sc\game\telemetry\v1"
set "PROTO_OUT=proto\generated"
if not exist "%PROTO_SRC%" mkdir "%PROTO_SRC%"
if not exist "%PROTO_OUT%" mkdir "%PROTO_OUT%"

if not exist "%PROTO_SRC%\api.proto" (
    echo [StarDeck] 正在从官方 cig-oss/starcitizen-sdk 下载 api.proto 和 types.proto...
    curl -sSL "https://raw.githubusercontent.com/cig-oss/starcitizen-sdk/main/crates/sc-telemetry-proto/proto/sc/game/telemetry/v1/api.proto" -o "%PROTO_SRC%\api.proto"
    curl -sSL "https://raw.githubusercontent.com/cig-oss/starcitizen-sdk/main/crates/sc-telemetry-proto/proto/sc/game/telemetry/v1/types.proto" -o "%PROTO_SRC%\types.proto"
)

if not exist "%PROTO_SRC%\api.proto" (
    echo [ERROR] 下载失败，请检查网络或手动放入 %PROTO_SRC%\api.proto 与 types.proto
    pause
    exit /b 1
)

echo [StarDeck] 正在编译 Python gRPC Stub...
python -m grpc_tools.protoc -I proto --python_out=%PROTO_OUT% --grpc_python_out=%PROTO_OUT% %PROTO_SRC%\types.proto %PROTO_SRC%\api.proto

if errorlevel 1 (
    echo [ERROR] proto 编译失败！
    pause
    exit /b 1
)

echo [OK] 编译完成！输出目录：%PROTO_OUT%
pause
