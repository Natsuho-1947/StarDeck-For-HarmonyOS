# Star Citizen 遥测接口与 StarDeck 端口中文对照表

> 数据来源：官方 `cig-oss/starcitizen-sdk`（`sc.game.telemetry.v1` / `api.proto` + `types.proto`）以及 Windows 实机 `ListTriggerableActions` 导出的 191 条真实动作。  
> 适用项目：[StarDeck For HarmonyOS](https://github.com/Natsuho-1947/StarDeck-For-HarmonyOS)（非官方开源项目，与 CIG 无关）。

---

## 一、网络端口与服务接口

| 端口 / 地址 | 协议 | 方向 | 鉴权方式 | 说明 | StarDeck 状态 |
|---|---|---|---|---|---|
| `127.0.0.1:2942` | gRPC (HTTP/2 / Protobuf) | 游戏客户端 → PC 桥接器 | Metadata：`authorization: Bearer <Passphrase>`（`Bearer ` 区分大小写） | 星际公民官方本地遥测服务（默认约 20 Hz 推送） | ✅ 已接入（默认明文回环，可选 `--tls`） |
| `0.0.0.0:29430/ws` | WebSocket (JSON) | PC 桥接器 ↔ FoldS 鸿蒙端 | 可选 `?token=<TOKEN>` | StarDeck 局域网实时转发与指令回传端口 | ✅ 已接入（需防火墙放行 TCP `29430`） |

### gRPC 服务方法（`GameTelemetryService`）

| RPC 方法 | 类型 | 中文功能说明 | 备注 |
|---|---|---|---|
| `TelemetryStream` | 服务端流（~20 Hz） | 持续推送游戏实时遥测帧 `TelemetryStreamResponse` | 口令错误或重设会返回 `UNAUTHENTICATED`；连续错多次短暂限流 `RESOURCE_EXHAUSTED` |
| `ListTriggerableActions` | 一元请求 | 获取当前场景下所有可触发的游戏动作列表（含 `action_name`、`category`、`holdable`） | 实机驾驶舱导出 **191** 个动作；徒步与驾驶舱列表不同 |
| `TriggerGameAction` | 一元请求 | 触发指定游戏动作（可选 `hold_ms` 按住时长，上限 10 秒） | 仅 `holdable=true` 的动作允许传 `hold_ms` |

### `TriggerGameAction` 返回状态枚举

| 状态码 | 枚举名 | 中文含义 |
|---|---|---|
| `0` | `UNSPECIFIED` | 未指定 |
| `1` | `OK` | 触发成功 |
| `2` | `UNKNOWN_ACTION` | 未知动作名 |
| `3` | `MAP_INACTIVE` | 当前操作映射未激活（如不在对应座位） |
| `4` | `RATE_LIMITED` | 触发过快，或上一个长按尚未释放 |
| `5` | `FAILED` | 执行失败 |
| `6` | `HOLD_NOT_ALLOWED` | 该动作不支持长按 `hold_ms` |
| `7` | `FILTERED` | 游戏当前屏蔽了该动作（如菜单、过场、昏迷） |

---

## 二、遥测数据字段中文全表（`TelemetryStreamResponse`）

> 所有遥测字段均为 **只读**。状态列图例：`✅` 已显示 / `⚙️` 已映射未使用或间接使用 / `🚫` 按需求忽略 / `➖` 暂未接入界面。

### 2.1 帧头 `FrameHeader`（每帧必带）

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `sequence` | `uint64` | 递增帧序号（重复表示重发同一帧） | ➖ |
| `game_time_unix_ms` | `int64` | 与服务器同步的游戏时钟（Unix 毫秒） | ➖ |

### 2.2 载具总状态 `VehicleFrame` → `VehicleState`（控制载具时存在）

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `name` | `string` | 载具本地化显示名称（无则回退 `class_name`） | ✅ |
| `class_name` | `string` | 载具内部类名（如 `RSI_Aurora_MR`） | ⚙️ 回退用 |
| `manufacturer` | `string` | 制造商名称 | ✅ |
| `type` | `enum` | 载具类型（`SPACESHIP` 飞船 / `GROUND` 地面车 / `GRAVLEV` 磁悬浮 / `BOAT` 船只） | ➖ |
| `lights_enabled` | `bool` | 外部探照灯是否开启 | ✅ |
| `doors.open_state` | `enum` | 舱门开闭状态（`OPENED` / `CLOSED`） | ✅ |
| `doors.lock_state` | `enum` | 舱门锁定状态（`UNLOCKED` / `LOCKED`） | ✅ |
| `health` | `float?` | 载具综合完好度（`0.0–1.0`，部分载具无此源则不设） | ✅（`HULL %`） |
| `master_mode.mode` | `enum` | 主模式（`NAVIGATION` / `SCM` / `STEALTH`） | ✅ |
| `master_mode.spooled` | `bool` | 主模式切换充能是否完成 | ✅ |

### 2.3 告警灯面板 `VehicleAnnunciator`（10 盏）

每盏灯支持状态：`NOMINAL` 正常 / `OFF` 关闭 / `MINOR_FLASHING` 轻微闪烁 / `MINOR_ON` 轻微常亮 / `MAJOR_FLASHING` 严重闪烁 / `MAJOR_ON` 严重常亮。

| 字段 | 中文说明 | StarDeck 状态 |
|---|---|---|
| `pwr` | 电力系统告警灯 | ✅ |
| `wpn` | 武器系统告警灯 | ✅ |
| `thr` | 推进系统告警灯 | ✅ |
| `shld` | 护盾系统告警灯 | ✅ |
| `cool` | 冷却系统告警灯 | ✅ |
| `qdrv` | 量子驱动告警灯 | ✅ |
| `radr` | 雷达 / 传感器告警灯 | ✅ |
| `prox` | 近距碰撞告警灯 | ✅ |
| `hit` | 受到弹体击中告警灯 | ✅ |
| `misl` | 导弹锁定 / 来袭告警灯 | ✅ |

### 2.4 飞行机械状态 `VehicleFlightState`

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `is_landed` | `bool` | 当前是否着陆停靠在表面 | ➖ |
| `gear` | `enum?` | 起落架状态（收起 / 展开中 / 已展开 / 收起中） | ✅ |
| `vtol` | `enum?` | 垂直起降推进器状态 | ✅ |
| `transformation` | `enum?` | 载具变形机构状态（如机翼展开/折叠） | ✅（`XFORM`） |

### 2.5 飞行控制设置 `VehicleFlightSettings`（19 项）

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `ifcs_coupled` | `Availability` | 耦合模式（开启=速度控制，关闭=解耦惯性） | ✅（`CPL`） |
| `ifcs_esp` | `Availability` | 增强摇杆精度辅助（ESP） | ✅（`ESP`） |
| `ifcs_gravity_compensation` | `Availability` | 重力补偿 | ➖ |
| `ifcs_g_safe` | `Availability` | G 力安全限制（防黑/红视） | ✅（`G-SAFE`） |
| `ifcs_cruise_mode` | `Availability` | 巡航控制 | ⚙️（API v1 无触发动作） |
| `ifcs_spacebreak_enables_boost` | `bool` | 太空刹车时是否同步启动加力 | ➖ |
| `ifcs_speed_limiter` | `Availability` | 限速器是否启用 | ✅（`LIM`） |
| `ifcs_proximity_assist` | `Availability` | 近距防撞减速辅助 | ✅（`PROX`） |
| `ifcs_proximity_assist_landing` | `Availability` | 着陆时的近距防撞辅助 | ➖ |
| `ifcs_stability` | `Availability` | 速度稳定辅助 | ➖ |
| `ifcs_core` | `Availability` | IFCS 核心（如姿态稳定）是否在线 | ➖ |
| `advanced_hud_enabled_scm` | `bool` | SCM 模式高级 HUD 显示 | ➖ |
| `advanced_hud_enabled_nav` | `bool` | NAV 模式高级 HUD 显示 | ➖ |
| `advanced_hud_labels` | `bool` | 额外目标与航点标签 | ➖ |
| `course_prediction` | `bool` | 预测航迹线（大型舰船） | ➖ |
| `ifcs_wind_compensation` | `Availability` | 大气风力补偿 | ➖ |
| `ifcs_g_safe_disabled_by_boost` | `bool` | 开加力时是否自动解除 G-Safe | ➖ |
| `ifcs_command_behaviour` | `Availability` | 气动舵面自动姿态稳定 | ➖ |
| `flight_light_amplification` | `bool` | 座舱夜视 / 弱光增强 | ✅（`NV`） |

### 2.6 飞行仪表 `VehicleFlightInstruments`

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `speed` | `float` | 当前速度（m/s） | ✅（速度弧表） |
| `hydrogen_fuel` | `float` | 氢燃料比例（`0.0–1.0`） | ✅（`HYD`） |
| `quantum_fuel` | `float?` | 量子燃料比例（`0.0–1.0`，无油箱载具不设） | ✅（`QTF`） |
| `g_meter` | `Gauge?` | 当前 G 力与历史峰值 G 力（可由 `v_ifcs_reset_gmeter_max` 重置） | ✅（`G / PEAK`） |
| `boost.engaged` | `bool` | 是否正在使用加力 | ⚙️ |
| `boost.output` | `float` | 当前加力输出比例（`0.0–1.0`） | ⚙️ |
| `boost.reserves` | `float` | 剩余加力储备（`0.0–1.0`） | ✅（`BST`） |
| `boost.critical` | `bool` | 加力储备是否低于临界值（需回充才能重启） | ⚙️ |
| `altitude` | `float?` | 海拔高度（米，仅靠近星球时提供） | ✅（未设/超限显示`超出范围`） |
| `radar_altitude` | `float` | 雷达离地高度（米；太空无地面时游戏报 `FLT_MAX`） | ✅（超限显示`超出范围`） |
| `vertical_speed_indicator` | `float` | 升降率 VSI（m/s） | ✅（`VSI`） |
| `atmospheric_density` | `float` | 当前大气密度（kg/m³） | ✅（`ATM`） |
| `heading` | `float` | 罗盘航向角（`0–360°`） | ✅（滚动罗盘） |

### 2.7 电源状态 `VehiclePowerState`（官方 v1 仅 9 路布尔开关，无电力格数）

| 字段 | 类型 | 中文说明 | 可控状态（实机 API v1） |
|---|---|---|---|
| `powerplants` | `bool` | 发电反应堆 / 主电源 | ✅ 可写（`v_power_set_on` / `off` / `toggle`） |
| `engines` | `bool` | 主引擎 / 推进器 | ✅ 可写（`v_power_set_thrusters_on` / `off` / `toggle`） |
| `weapons` | `bool` | 武器系统 | ✅ 可写（`v_power_set_weapons_on` / `off` / `toggle`） |
| `shield_generators` | `bool` | 护盾发生器（盾源） | ✅ 合并可写（`v_power_set_shields_on` / `off` / `toggle`） |
| `shield_emitters` | `bool` | 护盾发射器（盾发） | ✅ 同上合并控制 |
| `coolers` | `bool` | 冷却系统 | 🔒 只读（无触发接口） |
| `life_support` | `bool` | 生命维持系统 | 🔒 只读（无触发接口） |
| `gravity_generators` | `bool` | 重力发生器 | 🔒 只读（无触发接口） |
| `sensors` | `bool` | 雷达与传感器阵列 | 🔒 只读（无触发接口） |

> 注：官方 v1 `types.proto` **不包含** 整船总电力格上限（如 `14`）、各组件格数或温度/保险丝。

### 2.8 护盾 `VehicleShields`

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `level` | `float` | 护盾总百分比（`0.0–1.0`） | ✅ |
| `faces[]` | `float[]` | 各面护盾比例（1=气泡、2=前后、4=前后左右四象限） | ✅（动态弧条） |

### 2.9 量子跃迁 `VehicleQuantumTravel`

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `state` | `enum` | 状态：`OFF` 关 / `IDLE` 待命 / `ALIGNING` 校准中 / `TRAVELING` 跃迁中 / `COOLDOWN` 冷却中 | ✅（含 `NAV` 充能校准态增强） |
| `spool_ratio` | `float` | 充能进度（`0.0–1.0`） | ✅（`SPOOL`） |
| `calibration_ratio` | `float` | 校准进度（`0.0–1.0`） | ✅（`CALIB`） |
| `destination` | `LocationName?` | 目标名称（**仅锁定可见命名地标时提供**；动态任务信标可能为空） | ✅（空时回退提示任务信标/未命名信标） |
| `eta_seconds` | `float?` | 预计到达剩余秒数（**仅 `TRAVELING` 时提供；不含冷却倒计时**） | ✅（`COOLDOWN` 时无字段则显示 `--`） |
| `remaining_distance_m` | `double?` | 沿航线剩余距离（米，仅 `TRAVELING` 等有效） | ✅ |

> 注：官方 v1 **没有** `cooldown_seconds` 剩余冷却倒计时字段。StarDeck 不做本地猜测读秒，`COOLDOWN` 期间仅显示状态提示（若未来 CIG 在 `eta_seconds` 提供值则自动显示）。

### 2.10 武器与反制 `WeaponsFrame`

| 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|
| `preset_index` / `preset_name` | `uint32` / `string` | 当前武器编组编号 / 名称 | ✅（显示名称） |
| `weapons[].name` | `string` | 单把武器名称 | ➖ |
| `weapons[].is_powered` | `bool` | 是否通电 | ➖ |
| `weapons[].ready_to_fire` | `bool` | 是否就绪可开火 | ✅（统计 `x/y RDY`） |
| `weapons[].contained_in_preset` | `bool` | 是否属于当前武器编组 | ➖ |
| `countermeasures[]` | `enum + uint32` | 反制弹药数量（`DECOY` 红外干扰弹 / `NOISE` 雷达箔条） | ✅ |
| `settings.gimbals_locked` | `bool` | 万向节是否锁定 | ✅ |
| `settings.staggered_fire` | `bool` | 是否交错射击 | ➖ |
| `settings.use_lag_pips` / `use_single_pips` / `use_fading_pips` / `precision_lines` / `magnified_ui` / `fallback_convergence_distance` | `bool` | 武器准星 / 提前量与 HUD 显示设置 | ➖ |

### 2.11 角色体征、环境、位置与任务 `ActorFrame`

| 所属 | 字段 | 类型 | 中文说明 | StarDeck 状态 |
|---|---|---|---|---|
| `vitals` | `health` / `oxygen` / `hunger` / `thirst` | `Gauge` | 生命 / 血氧 / 饥饿 / 口渴（`current` + `max`） | ✅ |
| `vitals` | `body_temperature` | `Gauge` | 核心体温（℃） | ✅ |
| `vitals` | `heart_rate` | `float` | 心率（BPM） | ✅ |
| `vitals` | `gravity` | `float` | 当地重力加速度（G） | ✅ |
| `vitals` | `pressure` | `float` | 周围气压（atm） | ✅ |
| `vitals` | `intoxication_level` | `int32` | 药物中毒等级（0 清醒 / 1 轻度 / 2 中毒 / 3 过量） | ✅ |
| `environment` | `external_temperature` | `float` | 防护服外体感温度（℃） | ✅ |
| `environment` | `ambient_radiation_rate` | `float` | 环境辐射暴露率 | ✅ |
| `environment` | `breathable_atmosphere` | `bool` | 是否无需头盔直接呼吸 | ✅ |
| `state` | `locomotion` | `enum` | 移动状态（`ON_FOOT` 徒步 / `EVA` 太空行走 / `SEATED` 就座） | ✅（自动切换页面） |
| `state` | `crew_role` | `enum` | 乘员岗位（`PILOT` 驾驶 / `GUNNER` 炮手 / `CREW` 船员） | ✅ |
| `state` | `seat_name` | `string` | 当前座位名称 | ➖ |
| `state` | `operator_mode` | `enum?` | 座位操作模式（飞行/战斗/炮塔/导弹/扫描/采矿/量子/加油/打捞） | ✅ |
| `state` | `uec_balance` | `int64` | UEC 余额 | ✅ |
| `state` | `crime_stat` | `uint32` | 当前管辖区犯罪等级（CS） | ✅ |
| `state` | `player_name` | `string` | 玩家 ID | ⚙️ |
| `location` | `hierarchy[]` | `LocationName[]` | 星图位置层级（星系→行星→卫星→地点） | ✅ |
| `location` | `jurisdiction` | `LocationName?` | 当前所属法律管辖区 | ✅ |
| `location` | `armistice_zone` | `bool` | 是否处于停战区 | ✅ |
| `tracked_contract` | `revision` + `details` | `object?` | 当前追踪任务（ID、标题、发布人、当前目标文本、已完成/总目标数、截止时间戳） | ✅（飞船页与徒步页均显示） |

### 2.12 其他帧（离散事件、力反馈、炮塔、游戏性能）

| 帧 | 主要字段中文说明 | StarDeck 状态 |
|---|---|---|
| `EventsFrame` | 离散事件：角色生成 / 死亡 / 上座 / 离座 / 重生 / 倒地昏迷 | ➖ |
| `ForceFeedbackFrame` | 摇杆力反馈：角向/线向阻力与阻尼、开火后坐力、失速抖杆 | ➖ |
| `TurretFrame` | `light_amplification`：有人炮塔夜视模式 | ➖ |
| `GameFrame` | `state`（主菜单/加载中/游戏中）、`menu_open` 菜单是否打开、`game_mode` 模式 ID | ➖ |
| `GameFrame.debug` | **性能监控**：FPS、帧时间、主/渲染/GPU 耗时、显存、延迟/丢包、服务器 FPS、分片 ID（需开 `debug.displayinfo`） | 🚫 按需求永久忽略 |

---

## 三、实机可触发动作中文全表（源自 191 条实机导出）

### 3.1 灯光 `lights_controller`（3 条）

| `action_name` | 支持长按 | 中文功能说明 | StarDeck |
|---|---|---|---|
| `v_lights` | 否 | 切换外部探照灯 | ✅ `LIGHTS` |
| `v_lights_on` / `v_lights_off` | 否 | 打开 / 关闭外部探照灯 | ➖ |

### 3.2 电源 `spaceship_power`（12 条，官方全部）

| `action_name` | 支持长按 | 中文功能说明 | StarDeck |
|---|---|---|---|
| `v_power_set_on` / `v_power_set_off` / `v_power_toggle` | 否 | 主电源开 / 关 / 切换 | ✅ `PWR PLT` |
| `v_power_set_thrusters_on` / `off` / `toggle` | 否 | 推进引擎开 / 关 / 切换 | ✅ `ENG` |
| `v_power_set_weapons_on` / `off` / `toggle` | 否 | 武器电源开 / 关 / 切换 | ✅ `WPN` |
| `v_power_set_shields_on` / `off` / `toggle` | 否 | 护盾总组开 / 关 / 切换 | ✅ `SHLD` |

### 3.3 雷达 / 扫描 / 量子 / 对接 / 通用（8 条）

| 分类 | `action_name` | 支持长按 | 中文功能说明 | StarDeck |
|---|---|---|---|---|
| `spaceship_radar` | `v_invoke_ping` | 是 | 雷达脉冲扫描（Ping） | ✅ `PING`（单击） |
| `spaceship_scanning` | `v_scanning_trigger_scan` | 是 | 触发详细扫描 | ➖（需长按） |
| `spaceship_scanning` | `v_inc_scan_focus_level` / `v_dec_scan_focus_level` | 否 | 提高 / 降低扫描聚焦等级 | ➖ |
| `spaceship_quantum` | `v_toggle_qdrive_engagement` | 否 | 切换量子跃迁启动/中断 | ⚙️ `cycle_qt` |
| `spaceship_docking` | `v_toggle_docking_request` | 否 | 请求 / 取消对接 | ✅ `DOCK` |
| `spaceship_general` | `v_flightready` | 否 | 一键起飞准备（Flight Ready） | ✅ `READY` |
| `spaceship_general` | `v_self_destruct` | 否 | 自毁倒计时开关（高危，建议不要误绑） | ➖ |

### 3.4 座位与舱门 `seat_general`（26 条）

| `action_name` | 中文功能说明 | StarDeck |
|---|---|---|
| `v_toggle_all_doors` / `v_open_all_doors` / `v_close_all_doors` | 切换 / 打开 / 关闭全部舱门 | ✅ `DOORS`（toggle） |
| `v_toggle_all_doorlocks` / `v_lock_all_doors` / `v_unlock_all_doors` | 切换 / 锁定 / 解锁全部舱门 | ✅ `LOCK`（toggle） |
| `v_toggle_all_portlocks` / `v_lock_all_ports` / `v_unlock_all_ports` | 切换 / 锁定 / 解锁全部挂点端口 | ➖ |
| `v_light_amplification_toggle` / `_on` / `_off` | 切换 / 开启 / 关闭夜视弱光增强 | ✅ `NV`（toggle） |
| `v_eject` / `v_emergency_exit` | 弹射逃生 / 紧急脱离（高危） | ➖ |
| `v_enter_remote_turret_1` / `_2` / `_3` | 进入遥控炮塔 1 / 2 / 3 | ➖ |
| `v_operator_mode_cycle_forward` / `_back` | 切换下一个 / 上一个操作模式 | ➖ |
| `v_set_flight_mode` / `v_set_guns_mode` / `v_set_mining_mode` / `v_set_quantum_mode` / `v_set_refuel_mode` / `v_set_salvage_mode` / `v_set_scan_mode` | 直接切换到飞行 / 枪炮 / 采矿 / 量子 / 加油 / 打捞 / 扫描模式 | ➖ |

### 3.5 飞行与 IFCS `spaceship_movement`（51 条）

| `action_name` | 支持长按 | 中文功能说明 | StarDeck |
|---|---|---|---|
| `v_atc_request` | 否 | 呼叫塔台 / 机库门 | ✅ `ATC` |
| `v_atc_loading_area_request` | 否 | 请求货运装卸区 | ➖ |
| `v_toggle_landing_system` / `v_deploy_landing_system` / `v_retract_landing_system` | 否 | 切换 / 放下 / 收起起落架 | ✅ `GEAR` |
| `v_vtol_toggle` / `v_vtol_on` / `v_vtol_off` | 否 | 切换 / 开启 / 关闭垂直起降（VTOL） | ✅ `VTOL` |
| `v_transform_cycle` / `v_transform_deploy` / `v_transform_retract` | 否 | 切换 / 展开 / 收起载具变形机构 | ➖ |
| `v_master_mode_cycle` / `v_master_mode_set_nav` / `v_master_mode_set_scm` | 否 | 循环 / 切到 NAV / 切到 SCM 主模式 | ✅ `MODE` |
| `v_ifcs_vector_decoupling_toggle` / `_on` / `_off` | 否 | 切换 / 开启 / 关闭解耦飞行 | ✅ `CPL` |
| `v_ifcs_toggle_esp` | 否 | 切换增强摇杆精度（ESP） | ✅ `ESP` |
| `v_ifcs_toggle_gforce_safety` / `v_ifcs_gsafe_on` / `v_ifcs_gsafe_off` | 否 | 切换 / 开启 / 关闭 G-Safe | ✅ `G-SAFE` |
| `v_ifcs_speed_limiter_toggle` / `_on` / `_off` | 否 | 切换 / 开启 / 关闭限速器 | ✅ `LIM` |
| `v_ifcs_speed_limiter_up` / `v_ifcs_speed_limiter_down` | 是 | 调高 / 调低限速上限 | ➖ |
| `v_ifcs_proximity_assist_toggle` / `_on` / `_off` | 否 | 切换 / 开启 / 关闭近距防撞辅助 | ✅ `PROX` |
| `v_ifcs_reset_gmeter_max` | 否 | 重置 G 力峰值记录 | ✅ `RST G` |
| `v_ifcs_gravity_compensation_toggle` / `_on` / `_off` | 否 | 重力补偿切换 / 开 / 关 | ➖ |
| `v_ifcs_wind_compensation_toggle` / `_on` / `_off` | 否 | 风力补偿切换 / 开 / 关 | ➖ |
| `v_ifcs_stability_toggle` / `_on` / `_off` | 否 | 稳定辅助切换 / 开 / 关 | ➖ |
| `v_ifcs_core_toggle` / `_on` / `_off` | 否 | IFCS 核心切换 / 开 / 关 | ➖ |
| `v_ifcs_command_toggle` / `_on` / `_off` | 否 | 气动舵面稳定切换 / 开 / 关 | ➖ |
| `v_ifcs_throttle_swap_mode` / `_set_sticky` / `_set_normal` | 否 | 油门模式切换 / 粘性 / 普通 | ➖ |
| `v_flight_advanced_hud_toggle` / `_on` / `_off` | 否 | 高级 HUD 切换 / 开 / 关 | ➖ |

### 3.6 武器设置 `spaceship_weapons`（21 条）

| `action_name` | 中文功能说明 | StarDeck |
|---|---|---|
| `v_weapon_gimbals_state_toggle` / `_set_locked` / `_set_unlocked` | 万向节切换 / 锁定 / 解锁 | ✅ `GIMBALS`（武器页） |
| `v_weapon_staggered_fire_toggle` / `_off` / `_on` | 交错射击切换 / 关 / 开 | ✅ `STAGGER`（武器页） |
| `v_weapon_pip_toggle_lead_lag` / `_set_lead` / `_set_lag` | 瞄准提前量切换 / Lead / Lag | ✅ `LEAD / LAG`（武器页） |
| `v_weapon_pip_combination_type_toggle` / `_set_single` / `_set_combined_weapon_group` | 准星合并方式切换 / 单点 / 按武器组 | ✅ `PIP GROUP`（武器页） |
| `v_weapon_pip_fade_toggle` / `_on` / `_off` | 准星淡出效果切换 / 开 / 关 | ✅ `PIP FADE`（武器页） |
| `v_weapon_pip_prec_line_toggle` / `_on` / `_off` | 精准辅助线切换 / 开 / 关 | ✅ `PREC LINE`（武器页） |
| `v_weapon_ui_scale_toggle` / `_on` / `_off` | 武器 UI 缩放切换 / 开 / 关 | ✅ `UI SCALE`（武器页） |

### 3.7 `spaceship_mining` 采矿动作（6 条，全部已接通 `WorkPage`）

| `action_name` | holdable | 中文说明 | StarDeck 接入 |
|---|---|---|---|
| `v_toggle_mining_laser_type` | `false` | 切换采矿激光模式（碎裂 / 收集） | ✅ `LASER MODE` |
| `v_mining_use_consumable1` | `false` | 使用采矿消耗品 1 | ✅ `MOD 1` |
| `v_mining_use_consumable2` | `false` | 使用采矿消耗品 2 | ✅ `MOD 2` |
| `v_mining_use_consumable3` | `false` | 使用采矿消耗品 3 | ✅ `MOD 3` |
| `v_mining_use_permanent_modifier` | `false` | 使用采矿永久模组 | ✅ `PERM MOD` |
| `v_jettison_volatile_cargo` | `false` | 抛弃易爆货物（高危操作） | ✅ `JETTISON`（红色常亮键） |

### 3.8 `spaceship_salvage` 打捞与牵引光束动作（16 条，全部已接通 `WorkPage`）

| `action_name` | holdable | 中文说明 | StarDeck 接入 |
|---|---|---|---|
| `v_salvage_toggle_gimbal_mode` | `false` | 切换打捞万向节模式 | ✅ `GIMBAL` |
| `v_salvage_reset_gimbal` | `false` | 重置打捞万向节 | ✅ `RST GMB` |
| `v_salvage_increase_beam_spacing` | `false` | 增大打捞光束间距 | ✅ `SPACE +` |
| `v_salvage_decrease_beam_spacing` | `false` | 减小打捞光束间距 | ✅ `SPACE −` |
| `v_salvage_toggle_beam_spacing_axis` | `false` | 切换光束间距调整轴向 | ✅ `AXIS` |
| `v_salvage_focus_all_heads` | `false` | 聚焦全部打捞头 | ✅ `ALL HEAD` |
| `v_salvage_focus_left` | `false` | 聚焦左侧打捞头 | ✅ `HEAD L` |
| `v_salvage_focus_right` | `false` | 聚焦右侧打捞头 | ✅ `HEAD R` |
| `v_salvage_focus_fracture` | `false` | 聚焦结构碎裂模式 | ✅ `FRACTURE` |
| `v_salvage_focus_disintegrate` | `false` | 聚焦解体回收模式 | ✅ `DISINT` |
| `v_salvage_cycle_modifiers_focused` | `false` | 循环切换聚焦模组 | ✅ `MOD FOC` |
| `v_salvage_cycle_modifiers_left` | `false` | 循环切换左侧模组 | ✅ `MOD L` |
| `v_salvage_cycle_modifiers_right` | `false` | 循环切换右侧模组 | ✅ `MOD R` |
| `v_salvage_cycle_modifiers_structural` | `false` | 循环切换结构模组 | ✅ `MOD STR` |
| `tractor_beam_vehicle_increase_distance` | `false` | 舰载牵引光束拉远 | ✅ `TRCT +` |
| `tractor_beam_vehicle_decrease_distance` | `false` | 舰载牵引光束拉近 | ✅ `TRCT −` |

### 3.9 其余分类完整明细（实机 `actions.json` 全量核验）

| 分类 | `action_name` | holdable | 中文说明 |
|---|---|---|---|
| `spaceship_target_hailing` | `v_target_hail` | `false` | 呼叫当前锁定目标通讯（Bridge 已登记 `target_hail`） |
| `player` | `mobiglas` | `false` | 打开 / 关闭 mobiGlas |
| `player` | `toggleEquipHelmet` | `false` | 穿 / 脱头盔 |
| `player` | `toggle_flashlight` | `false` | 开关头灯 / 手电筒 |
| `player` | `v_starmap` | `false` | 打开星图 |
| `player` | `visor_wipe` | `false` | 擦拭面罩 |
| `player_choice` | `pc_pit_inventory` | `false` | 打开随身物品栏（PIT Inventory） |
| `player_input_optical_tracking` | `foip_cyclechannel` | `false` | 切换 FOIP 通道 |
| `player_input_optical_tracking` | `foip_viewownplayer` | `true` | 按住查看自己面部/角色 |
| `player_input_optical_tracking` | `headtrack_enabled` | `false` | 开关头部追踪 |
| `player_input_optical_tracking` | `headtrack_recenter_device` | `false` | 重置头部追踪中心 |
| `player_input_optical_tracking` | `hmd_recenter` | `false` | 重置 VR/HMD 视角中心 |
| `player_input_optical_tracking` | `hmd_theater_mode_toggle` | `false` | 切换 HMD 影院模式 |
| `player_input_optical_tracking` | `hmd_toggle` | `false` | 开关 HMD 显示 |
| `player_emotes` (34) | `emote_agree`, `emote_angry`, `emote_atease`, `emote_attention`, `emote_blah`, `emote_bored`, `emote_bow`, `emote_burp`, `emote_cheer`, `emote_chicken`, `emote_clap`, `emote_come`, `emote_cry`, `emote_dance`, `emote_disagree`, `emote_failure`, `emote_flex`, `emote_flirt`, `emote_gasp`, `emote_gloat`, `emote_greet`, `emote_laugh`, `emote_launch`, `emote_point`, `emote_rude`, `emote_salute`, `emote_sit`, `emote_sleep`, `emote_smell`, `emote_taunt`, `emote_threaten`, `emote_wait`, `emote_wave`, `emote_whistle` | `false` | 角色表情动作（全部为 `holdable: false`） |
