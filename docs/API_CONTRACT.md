# StarDeck For HarmonyOS — WebSocket API Contract (v0.1)

本契约定义 **PC 端 Python Bridge** 与 **HarmonyOS 7（FoldS）客户端** 之间的局域网 WebSocket 通信协议。

所有 Star Citizen 原生 gRPC / Protobuf 细节均被隔离在 Bridge 内部；未来游戏版本更新 `.proto` 字段时，只需调整 `bridge/grpc_adapter.py`，鸿蒙客户端无需改动。

---

## 1. 连接与鉴权

- **默认地址**：`ws://<PC_LAN_IP>:29430/ws`
- **可选 Token 鉴权**：若 Bridge 以 `--token <SECRET>` 启动，客户端连接 URL 携带 `?token=<SECRET>`（或在首条消息发送 `{ "type": "auth", "token": "<SECRET>" }`）。
- **消息格式**：UTF-8 JSON 文本帧，每条消息都包含顶层字段 `type` 和 `ts`（Unix 毫秒时间戳）。
- **推送频率**：
  - 游戏后端 / Mock 默认采样频率：**20 Hz**
  - Bridge 默认对客户端推送：**10 Hz**（`--hz 10`，可调 `1–20`），避免折叠屏副屏长时间亮屏发热。

---

## 2. Bridge → App（服务端下行）

### 2.1 `hello`（连接成功后的首帧握手）

```json
{
  "type": "hello",
  "ts": 1798213200000,
  "protocolVersion": "0.1",
  "source": "mock",
  "bridgeVersion": "0.1.0",
  "streamHz": 10,
  "capabilities": {
    "writeActions": true,
    "directPipControl": false,
    "armorTelemetry": true
  },
  "actions": [
    { "id": "toggle_landing_gear", "label": "起落架", "group": "flight", "enabled": true },
    { "id": "toggle_lights", "label": "外灯", "group": "flight", "enabled": true }
  ]
}
```

> **设计原则（诚实边界）**：
> - `capabilities.directPipControl`：默认设为 `false`（实机取决于 `ListTriggerableActions` 是否开放细粒度电力格控制；Mock 模式下设为 `true` 以便调试交互）。
> - 客户端必须以 `actions[]` 列表动态决定哪些控制按钮可点击，严禁假设官方 API 支持未声明的战斗/宏指令。

### 2.2 `telemetry`（实时遥测帧）

```json
{
  "type": "telemetry",
  "ts": 1798213200100,
  "mode": "FLIGHT",
  "ship": {
    "name": "Aegis Sabre",
    "manufacturer": "AEGS",
    "callsign": "UEE-042"
  },
  "flight": {
    "speedMps": 214.6,
    "scmMps": 230.0,
    "altitudeM": 1820,
    "hydrogenPct": 82.4,
    "quantumPct": 67.1,
    "qtActive": false,
    "qtCountdownSec": 0,
    "landingGearDown": false,
    "lightsOn": true,
    "coupled": true,
    "masterMode": "SCM"
  },
  "defense": {
    "shieldPct": 91.5,
    "shieldRegenPctPerSec": 4.2,
    "shieldState": "CHARGING",
    "armorPct": 96.0,
    "hullPct": 100.0
  },
  "power": {
    "totalBudget": 12,
    "usedBudget": 10,
    "pool": [
      {
        "id": "weapons",
        "label": "武器",
        "current": 3,
        "baseRequired": 1,
        "max": 6,
        "tempPct": 34.0,
        "healthPct": 100.0,
        "powered": true
      },
      {
        "id": "shields",
        "label": "护盾",
        "current": 4,
        "baseRequired": 2,
        "max": 6,
        "tempPct": 48.0,
        "healthPct": 97.5,
        "powered": true
      },
      {
        "id": "thrusters",
        "label": "推进",
        "current": 3,
        "baseRequired": 1,
        "max": 6,
        "tempPct": 41.0,
        "healthPct": 99.0,
        "powered": true
      }
    ]
  },
  "engineering": {
    "fusesOk": 4,
    "fusesTotal": 4,
    "coolantTempPct": 38.5,
    "powerDrawPct": 83.3,
    "alerts": []
  },
  "vitals": {
    "healthPct": 100,
    "oxygenPct": 98,
    "crimeStat": 0
  }
}
```

字段说明：
- `mode`：枚举 `"ON_FOOT" | "FLIGHT" | "ENGINEERING" | "MINING" | "SALVAGE" | "SCANNING"`
- `power.pool[]`：对应新版 **资源网络 Power Pips（拉格子）**：
  - `baseRequired`：维持组件在线所需的最低基础格（Base Segment）
  - `current`：当前已分配能量格（`0..max`）
  - `max`：该系统最大可分配能量格
- `defense.shieldState`：`"ONLINE" | "CHARGING" | "DAMAGED" | "OFFLINE"`
- `defense.armorPct`：Alpha 5.0 工程学装甲状态百分比
- `engineering.alerts[]`：字符串数组，如 `["SHIELD_TEMP_HIGH", "FUSE_BLOWN"]`

### 2.3 `action_result`（指令回执）

```json
{
  "type": "action_result",
  "ts": 1798213200250,
  "reqId": "req-1001",
  "actionId": "toggle_landing_gear",
  "ok": true,
  "message": "ok"
}
```

### 2.4 `pong`

```json
{ "type": "pong", "ts": 1798213201000, "clientTs": 1798213200990 }
```

---

## 3. App → Bridge（客户端上行）

### 3.1 `trigger_action`

```json
{
  "type": "trigger_action",
  "reqId": "req-1001",
  "actionId": "toggle_landing_gear"
}
```

### 3.2 `set_pip`（仅在 `capabilities.directPipControl == true` 时启用）

```json
{
  "type": "set_pip",
  "reqId": "req-1002",
  "poolId": "shields",
  "target": 5
}
```

### 3.3 `set_mode`（仅 Mock 模式调试切页用）

```json
{ "type": "set_mode", "mode": "ENGINEERING" }
```

### 3.4 `ping`

```json
{ "type": "ping", "clientTs": 1798213200990 }
```

---

## 4. 错误码约定

`action_result.ok == false` 时，`message` 返回简短可读原因：
- `unknown_action`：不在 `actions[]` 白名单内
- `write_disabled`：Bridge 未开启写入或游戏 `server.game.telemetry.trigger.actions.enabled != 1`
- `pip_control_unsupported`：当前后端不支持直接设置 Power Pips 格数
- `budget_exceeded`：Mock 模式下总能量格超出 `totalBudget`
