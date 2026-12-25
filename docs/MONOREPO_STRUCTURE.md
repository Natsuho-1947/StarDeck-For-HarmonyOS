# Monorepo Structure

`StarDeck-For-HarmonyOS` 采用轻量化 Monorepo 架构，让 **HarmonyOS 7（FoldS）客户端**、**Python PC Bridge** 与 **通信契约文档** 保持单一仓库版本同步。

```text
StarDeck-For-HarmonyOS/
├── apps/
│   └── harmonyos7/              # HarmonyOS 7 (API 26) ArkTS 工程，重点适配 FoldS
│       ├── AppScope/            # 包名、应用名、M1 分层图标
│       └── entry/src/main/ets/
│           ├── components/      # PowerPipsPanel (-/+ 步进能量格)
│           ├── entryability/    # EntryAbility 深色沉浸启动
│           ├── models/          # 契约模型 + 离线多船型 Debug 预设
│           ├── pages/           # Index 主界面 (展开双栏 MFD / 折叠单列)
│           └── services/        # TelemetryClient WebSocket 长连接
├── assets/
│   └── brand/                   # M1 (Fold Star) 黑底/白底/透明前景 SVG & PNG + 分享横幅
├── bridge/                      # PC 端 Python 桥接服务 (Windows 实机 + macOS Mock)
│   ├── proto/                   # 本地提取的 Star Citizen .proto / stubs（已 gitignore）
│   ├── scripts/                 # dump_actions.py / start_mock.bat / build_windows.bat
│   ├── tests/                   # 单元测试
│   ├── grpc_adapter.py          # 官方 127.0.0.1:2942 gRPC 适配骨架
│   ├── mock_source.py           # 20 Hz 多船型动态配件仿真源
│   └── server.py                # 局域网 WebSocket 服务入口
├── docs/
│   ├── ci-template/
│   │   └── bridge-ci.yml        # GitHub Actions CI 模板（移至 .github/workflows/ 即可启用）
│   ├── API_CONTRACT.md          # Bridge ↔ HarmonyOS WebSocket JSON 契约
│   └── MONOREPO_STRUCTURE.md    # 本文档
├── .gitignore
├── LICENSE
└── README.md
```

## DevEco 拉取工作流

- **HarmonyOS 端（FoldS / DevEco Studio）**：直接打开仓库内的 `apps/harmonyos7/`，每次只需 `git pull` 即可同步最新 UI 与逻辑（**签名文件与 `.hvigor/` 已被 `.gitignore` 忽略**，不会被覆盖）。
- **PC 端（Windows 游戏机）**：只需运行 `bridge/` 目录（或后续 CI 打包的单文件 `stardeck-bridge.exe`）。
