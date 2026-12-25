<div align="center">
  <img src="assets/brand/social-preview.png" width="100%" alt="StarDeck For HarmonyOS Banner">

  <br/>

  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/icon-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="assets/brand/icon-light.svg">
    <img src="assets/brand/icon-dark.svg" width="56" height="56" alt="StarDeck For HarmonyOS Logo">
  </picture>

  <h1>StarDeck For HarmonyOS</h1>
  <p><strong>HarmonyOS 7 (API 26) foldable companion MFD &amp; telemetry console for Star Citizen</strong></p>
  <p>面向 HarmonyOS 7（重点适配 <strong>FoldS 折叠屏</strong>）的星际公民实时遥测副屏与控制台</p>

  <p>
    <img src="https://img.shields.io/badge/HarmonyOS-7_(API_26)-000000?style=flat-square" alt="HarmonyOS 7 API 26">
    <img src="https://img.shields.io/badge/Device-FoldS_Adaptive-111111?style=flat-square" alt="FoldS Adaptive">
    <img src="https://img.shields.io/badge/Bridge-Python_WebSocket_%2B_gRPC-18181B?style=flat-square" alt="Python Bridge">
    <img src="https://img.shields.io/badge/License-MIT-27272A?style=flat-square" alt="MIT License">
  </p>
</div>

> **Disclaimer / 免责声明**
>
> Unofficial community open-source companion project. **Not affiliated with, endorsed by, or sponsored by Cloud Imperium Games (CIG), Corsair/Elgato, or Huawei.**
> 本项目为非官方社区开源项目，与 Cloud Imperium Games (CIG)、Corsair/Elgato 及华为无任何隶属或授权关系。
>
> 仅通过 *Star Citizen* 官方提供的本地 Telemetry API（`127.0.0.1:2942` gRPC）读取个人实时会话数据与触发官方允许的非战斗指令，**不读取游戏内存、不修改游戏文件、不绕过 EAC、不支持跨玩家数据聚合或共享。**

---

## Architecture / 架构

```text
[Star Citizen Client]
  └── 127.0.0.1:2942 (Official Telemetry API: gRPC + Protobuf, Passphrase auth)
           │
           ▼
[bridge/ — Python PC Bridge]
  ├── --mock mode: 20 Hz simulated telemetry (develop & test on macOS without the game)
  ├── --mode grpc: connects to local Star Citizen gRPC server with passphrase
  └── exposes LAN WebSocket (ws://<PC-IP>:29430/ws) + optional token auth
           │
           ▼
[apps/harmonyos7/ — ArkTS / ArkUI (API 26, FoldS)]
  ├── Unfolded (dual-pane MFD): Flight/Status + Resource Network Power Pips & Actions
  └── Folded (compact deck): Key vitals, Power Pips summary, quick trigger actions
```

## Quick Start / 快速开始

### 1. macOS 模拟联调（无需游戏 / 无需 Windows）

```bash
cd bridge
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python3 server.py --mock --host 0.0.0.0 --port 29430
```

在 DevEco Studio 打开 `apps/harmonyos7/`，在 App 顶部连接栏填入 `ws://<你的Mac局域网IP或模拟器回环>:29430/ws` 即可测试全套 UI、Power Pips 能量格实时刷新、场景切换与按钮反馈。

### 2. Windows PC 实机准备

1. 在游戏 `Options -> Comms, FOIP, VR & Head Tracking -> Game Telemetry` 开启遥测与动作触发（或在 `user.cfg` 添加 `server.game.telemetry.enabled = 1` 与 `server.game.telemetry.trigger.actions.enabled = 1`）。
2. 将 `bridge/` 复制到 Windows PC，安装依赖：`pip install -r requirements.txt`。
3. 导出当前游戏版本真实可用的指令列表（需先按社区工具把 `.proto` 放入 `bridge/proto/`，**切勿将提取自游戏客户端的 `.proto` 提交至公开仓库**）：
   ```powershell
   bridge\scripts\start_mock.bat   # 先验证局域网与防火墙放行
   python bridge\scripts\dump_actions.py --passphrase <游戏内的口令>
   ```
4. 实机桥接模式（`.proto` 映射完成后启动）：
   ```powershell
   python bridge\server.py --mode grpc --passphrase <游戏内的口令> --host 0.0.0.0 --port 29430
   ```

## Project Layout / 目录结构

```text
StarDeck-For-HarmonyOS/
├── assets/brand/        # M1 (Fold Star) icon SVG/PNG & social-preview banner
├── docs/
│   ├── API_CONTRACT.md      # WebSocket JSON contract shared by Bridge & HarmonyOS 7 app
│   ├── MONOREPO_STRUCTURE.md
│   └── ci-template/         # Ready-to-enable GitHub Actions CI workflow template
├── bridge/              # Python Bridge (mock + gRPC adapter scaffold + Windows scripts)
└── apps/harmonyos7/     # HarmonyOS 7 (API 26) ArkTS project for FoldS
```

## License

MIT — see [LICENSE](LICENSE). Note: game client `.proto` descriptors extracted locally are excluded via `.gitignore` and are not covered by this license.
