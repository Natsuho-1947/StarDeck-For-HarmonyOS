# StarDeck For HarmonyOS 隐私政策与免责声明 / Privacy Policy & Disclaimer

**生效日期 / Effective Date:** 2026-12-29  
**适用版本 / Version:** v0.3.0 (`com.stardeck.sdoh`)  
**开源仓库 / Repository:** https://github.com/Natsuho-1947/StarDeck-For-HarmonyOS

---

## 中文版

### 一、隐私政策（零数据收集声明）

**StarDeck For HarmonyOS**（以下简称“本应用”）是一款完全开源、本地运行的非官方伴侣工具。我们高度重视您的隐私安全，特此声明：

1. **不收集任何个人信息**：本应用**不设账号体系、不接入任何第三方统计/广告 SDK、不收集、不上传、不共享**您的姓名、手机号、设备标识、位置信息、游戏账号或游戏口令（Session Passphrase）。
2. **纯局域网直连通信**：本应用仅通过您主动填写的局域网 WebSocket 地址（例如 `ws://192.168.x.x:29430/ws`）连接您自己在 PC 上运行的开源 Bridge 服务；所有遥测与指令数据均仅在您的家庭/本地局域网内流转，不会发送至开发者或任何外部服务器。
3. **本地存储内容**：本应用仅在设备本地 `preferences`（`stardeck_prefs`）中保存以下两项非敏感偏好设置，您可以随时在系统应用设置中清除应用数据以删除：
   - `bridge_url`：您自行输入的 PC Bridge 局域网连接地址；
   - `privacy_accepted`：您是否已阅读并同意本隐私政策与免责声明的标记。
4. **权限使用说明**：本应用仅申请两项基础系统授权权限，无任何敏感权限（如定位、通讯录、相册、文件、麦克风等）：
   - `ohos.permission.INTERNET`：仅用于连接您指定的局域网 PC Bridge WebSocket 服务；
   - `ohos.permission.VIBRATE`：仅用于在您点击控制按键或拨动限速滚轮时提供触感反馈。
5. **同意前零行为**：在您首次启动并点击“同意并继续”之前，本应用不会发起任何网络连接或调用震动硬件。
6. **PC 端凭证安全**：配套 Windows Bridge 的游戏遥测口令（Session Passphrase）仅保存在您本机 Windows 凭据管理器中（不写入明文配置文件、不上传网络）。

### 二、免责声明

1. **非官方社区开源项目**：本应用为独立开源社区作品，**与 Cloud Imperium Games (CIG)、*Star Citizen*、Corsair/Elgato 或华为（Huawei）无任何隶属、授权、背书或赞助关系**。文中提及的游戏名称与商标均归其各自权利人所有。
2. **官方接口合规说明**：配套 PC Bridge 仅通过 *Star Citizen* 官方提供的本地 Telemetry API（默认 `127.0.0.1:2942`，gRPC）读取当前个人会话数据并触发官方允许的指令，**不读取或注入游戏内存、不修改游戏文件、不绕过反作弊机制（EAC）、不支持跨玩家数据共享或聚合**。
3. **使用风险提示**：本应用按“现状（AS IS）”依据 MIT 开源协议提供。因官方游戏更新、API 变更、网络环境或用户误操作（如在游戏内触发自毁、抛弃货物、起飞准备等）导致的任何后果或游戏内损失，开发者不承担任何直接或间接责任。

### 三、联系我们

如对本隐私政策或免责声明有任何疑问、建议或数据安全反馈，请通过 GitHub Issues 联系我们：  
https://github.com/Natsuho-1947/StarDeck-For-HarmonyOS/issues

---

## English

### 1. Privacy Policy (Zero Data Collection)

**StarDeck For HarmonyOS** (the "App") is an open-source, local-first companion application.

1. **No Personal Data Collected**: The App has **no user accounts, no analytics or ad SDKs, and does not collect, transmit, or share** personal information, device identifiers, location, game account credentials, or your Star Citizen Session Passphrase.
2. **Local LAN Only**: All telemetry and action messages travel solely over your local network between this device and the open-source PC Bridge you run yourself (e.g. `ws://192.168.x.x:29430/ws`). No data is sent to the developer or any external server.
3. **Local Preferences**: Only two non-sensitive values are stored locally on the device (`stardeck_prefs`): `bridge_url` (the LAN URL you enter) and `privacy_accepted` (consent flag). You can remove them anytime by clearing App Data in system settings.
4. **Minimal Permissions**: Only two normal `system_grant` permissions are declared:
   - `ohos.permission.INTERNET` — connects to your local PC Bridge WebSocket endpoint.
   - `ohos.permission.VIBRATE` — provides tactile haptic feedback on button taps and speed limiter ticks.
5. **No Activity Before Consent**: No network requests or haptic calls are made prior to accepting this notice on first launch.
6. **PC Credential Storage**: On the companion Windows Bridge, your game Session Passphrase is stored exclusively in Windows Credential Manager (never in plaintext config files).

### 2. Disclaimer

1. **Unofficial Community Project**: Not affiliated with, endorsed by, or sponsored by **Cloud Imperium Games (CIG)**, *Star Citizen*, Corsair/Elgato, or Huawei. All trademarks belong to their respective owners.
2. **Official API Only**: The companion PC Bridge strictly uses Star Citizen's official local Telemetry API (`127.0.0.1:2942`, gRPC). It **does not read game memory, modify game files, bypass EAC, or aggregate player data**.
3. **No Warranty**: Provided "AS IS" under the MIT License. The author is not responsible for in-game losses or breakage caused by game/API updates, network issues, or triggered in-game actions.

### 3. Contact

Please open an issue at https://github.com/Natsuho-1947/StarDeck-For-HarmonyOS/issues for any privacy or security inquiries.
