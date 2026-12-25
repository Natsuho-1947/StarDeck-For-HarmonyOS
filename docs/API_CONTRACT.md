# StarDeck For HarmonyOS — WebSocket API Contract (v0.2)

本契约基于 *Star Citizen* 官方开源 SDK（`cig-oss/starcitizen-sdk`）中的 `sc.game.telemetry.v1`（`api.proto` + `types.proto`）设计，并明确排除客户端/服务器性能监控（FPS / VRAM / Ping / Server FPS）。

---

## 1. 连接与鉴权

- **Bridge 对外 WebSocket**：`ws://<PC_LAN_IP>:29430/ws`（可选 `?token=<SECRET>`）
- **Bridge 对游戏本地 gRPC**：`127.0.0.1:2942`，每个 RPC 必须携带 metadata：
  ```text
  authorization: Bearer <passphrase>
  ```
  （`"Bearer "` 区分大小写。）
- **下发频率**：游戏原生 20 Hz；Bridge 默认推送 **10 Hz**（`--hz 10`）。

---

## 2. Bridge → App（服务端下行）

### 2.1 `hello`

```json
{
  "type": "hello",
  "ts": 1798213200000,
  "protocolVersion": "0.2",
  "source": "mock",
  "bridgeVersion": "0.2.0",
  "streamHz": 10,
  "capabilities": {
    "writeActions": true,
    "holdableActions": true,
    "powerBoolState": true,
    "powerGridControl": true
  },
  "actions": [
    { "id": "toggle_gear", "label": "GEAR", "category": "flight", "holdable": false, "enabled": true },
    { "id": "v_invoke_ping", "label": "PING", "category": "scanner", "holdable": true, "enabled": true }
  ]
}
```

> **诚实边界说明**：
> - `capabilities.powerBoolState`：官方 `sc.game.telemetry.v1` 原生支持 9 路布尔开关状态（`VehiclePowerState`）。
> - `capabilities.powerGridControl`：官方 `v1` `.proto` 暂未暴露逐配件 Power Pips 格数；Mock / 离线调试模式设为 `true` 用于体验扁条电力网格，实机默认设为 `false`。

### 2.2 `telemetry`

包含两大顶层场景，前端按 `actor.locomotion` 自动切换（`SEATED` → 船用 MFD；`ON_FOOT` / `EVA` → 角色模式）：

- `annunciators`（10 盏警示灯，`NOMINAL | OFF | MINOR_FLASHING | MINOR_ON | MAJOR_FLASHING | MAJOR_ON`）：
  `pwr`, `wpn`, `thr`, `shld`, `cool`, `qdrv`, `radr`, `prox`, `hit`, `misl`
- `vehicle`：
  - `name`, `manufacturer`, `healthPct`, `lightsOn`, `doorsOpen`, `doorsLocked`
  - `masterMode`（`SCM | NAV | STEALTH`）, `masterModeSpooled`
  - `gearState` / `vtolState`（`RETRACTED | DEPLOYING | DEPLOYED | RETRACTING`）
  - `flight`：`speedMps`, `scmMps`, `altitudeM`, `radarAltitudeM`, `vsiMps`, `headingDeg`, `gCurrent`, `gPeak`, `atmosphericDensity`, `hydrogenPct`, `quantumPct`, `boostEngaged`, `boostOutputPct`, `boostReservesPct`, `boostCritical`
  - `ifcs`：`coupled`, `esp`, `gSafe`, `cruise`, `speedLimiter`, `proximityAssist`, `nightVision`
  - `quantum`：`state`（`OFF | IDLE | ALIGNING | TRAVELING | COOLDOWN`）, `spoolPct`, `calibrationPct`, `destination`, `etaSec`, `remainingDistanceM`
  - `shields`：`levelPct`, `facesPct[]`（1 / 2 / 4 面）
  - `powerBool`：`powerplants`, `engines`, `weapons`, `coolers`, `lifeSupport`, `gravityGenerators`, `sensors`, `shieldGenerators`, `shieldEmitters`
- `weapons`：`presetName`, `readyCount`, `totalCount`, `gimbalsLocked`, `decoyCount`, `noiseCount`
- `powerGrid`（预留扁条电力网格）：`totalBudget`, `usedBudget`, `pool[]`（每项含 `id`, `label`, `short`, `current`, `baseRequired`, `max`, `powered`）
- `actor`：`playerName`, `locomotion`（`ON_FOOT | EVA | SEATED`）, `crewRole`, `operatorMode`, `healthPct`, `oxygenPct`, `hungerPct`, `thirstPct`, `bodyTempC`, `heartRateBpm`, `gravityG`, `pressureAtm`, `intoxLevel`, `externalTempC`, `radiationRate`, `breathable`, `locationPath`, `jurisdiction`, `armisticeZone`, `crimeStat`, `uecBalance`, `contractTitle`, `contractObjective`, `contractCompleted`, `contractTotal`, `contractEtaSec`

---

## 3. App → Bridge（客户端上行）

- `{ "type": "trigger_action", "reqId": "...", "actionId": "...", "holdMs": 0 }`（`holdMs` 可选，最长 `10000`）
- `{ "type": "set_power_bool", "reqId": "...", "key": "coolers", "value": false }`
- `{ "type": "set_pip", "reqId": "...", "poolId": "shields", "target": 5 }`（仅 `powerGridControl == true`）
- `{ "type": "ping", "clientTs": 1798213200000 }`
