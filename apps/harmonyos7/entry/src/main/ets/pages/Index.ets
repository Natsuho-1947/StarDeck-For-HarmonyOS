import {
  ActionItem,
  ActionResultMessage,
  createDebugShipFrame,
  createPlaceholderFrame,
  DEBUG_MODES,
  HelloMessage,
  PipPoolItem,
  TelemetryFrame
} from '../models/TelemetryModels';
import { TelemetryClient } from '../services/TelemetryClient';
import { PowerPipsPanel } from '../components/PowerPipsPanel';

@Entry
@Component
struct Index {
  @State bridgeUrl: string = 'ws://127.0.0.1:29430/ws';
  @State showSettings: boolean = false;
  @State debugMode: boolean = false;
  @State debugShipIdx: number = 0;
  @State connStatus: string = 'DISCONNECTED';
  @State sourceName: string = 'offline';
  @State lastFeedback: string = '未连接 Bridge — 可点右上 DEBUG 离线演练多船型与 -/+ 能量格';
  @State directPipControl: boolean = false;
  @State actions: ActionItem[] = [];
  @State frame: TelemetryFrame = createPlaceholderFrame();
  @State isUnfoldedWide: boolean = false;

  private client: TelemetryClient | null = null;

  aboutToAppear(): void {
    this.client = new TelemetryClient({
      onStatusChange: (status: string, detail: string) => {
        this.connStatus = status;
        if (status === 'CONNECTED') {
          this.lastFeedback = `已连接 ${detail}`;
        } else if (status === 'ERROR') {
          this.lastFeedback = `连接异常：${detail}`;
        } else if (status === 'DISCONNECTED') {
          this.sourceName = 'offline';
        }
      },
      onHello: (hello: HelloMessage) => {
        this.sourceName = hello.source;
        this.directPipControl = hello.capabilities.directPipControl;
        this.actions = hello.actions;
        if (hello.source === 'mock') {
          this.debugMode = true;
        }
        this.lastFeedback = `握手成功 · ${hello.source.toUpperCase()} (${hello.streamHz}Hz)`;
      },
      onTelemetry: (nextFrame: TelemetryFrame) => {
        this.frame = nextFrame;
      },
      onActionResult: (result: ActionResultMessage) => {
        this.lastFeedback = result.ok
          ? `指令完成：${result.actionId}`
          : `指令失败：${result.actionId} (${result.message})`;
      }
    });
  }

  aboutToDisappear(): void {
    if (this.client) {
      this.client.disconnect();
    }
  }

  private toggleDebugMode(): void {
    this.debugMode = !this.debugMode;
    if (this.debugMode && this.connStatus !== 'CONNECTED') {
      this.frame = createDebugShipFrame(this.debugShipIdx);
      this.lastFeedback = `已进入本地 DEBUG · ${this.frame.ship.name}（${this.frame.power.pool.length} 配件）`;
    } else if (!this.debugMode && this.connStatus !== 'CONNECTED') {
      this.frame = createPlaceholderFrame();
      this.lastFeedback = '已退出本地 DEBUG';
    }
  }

  private handleAdjustPip(poolId: string, delta: number): void {
    let current: number = 0;
    let maxPips: number = 0;
    let found: boolean = false;
    for (let i = 0; i < this.frame.power.pool.length; i++) {
      const p: PipPoolItem = this.frame.power.pool[i];
      if (p.id === poolId) {
        current = p.current;
        maxPips = p.max;
        found = true;
        break;
      }
    }
    if (!found) {
      return;
    }
    const target: number = current + delta;
    if (target < 0) {
      this.lastFeedback = `[DEBUG] 已到达最小 0 格`;
      return;
    }
    if (target > maxPips) {
      this.lastFeedback = `[DEBUG] 已到达该配件上限 ${maxPips} 格`;
      return;
    }
    this.handleSetPip(poolId, target);
  }

  private handleSetPip(poolId: string, target: number): void {
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.setPip(poolId, target);
      return;
    }
    if (!this.debugMode) {
      return;
    }
    // Local offline Debug recalculation (no Mac Bridge needed)
    let usedOther: number = 0;
    let poolFound: PipPoolItem | null = null;
    for (let i = 0; i < this.frame.power.pool.length; i++) {
      const p: PipPoolItem = this.frame.power.pool[i];
      if (p.id === poolId) {
        poolFound = p;
      } else {
        usedOther += p.current;
      }
    }
    if (!poolFound || target < 0 || target > poolFound.max) {
      return;
    }
    if (usedOther + target > this.frame.power.totalBudget) {
      this.lastFeedback = `总能量预算已满（${this.frame.power.totalBudget} 格），先减掉别的配件`;
      return;
    }

    const updatedPools: PipPoolItem[] = this.frame.power.pool.map((p: PipPoolItem): PipPoolItem => {
      if (p.id !== poolId) {
        return p;
      }
      const ratio: number = target / (p.max > 0 ? p.max : 1);
      return {
        id: p.id,
        label: p.label,
        current: target,
        baseRequired: p.baseRequired,
        max: p.max,
        tempPct: Math.round(22 + ratio * 62),
        healthPct: p.healthPct,
        powered: target >= p.baseRequired
      };
    });

    const newUsed: number = usedOther + target;
    const shieldPool: PipPoolItem | undefined = updatedPools.find((p: PipPoolItem) => p.id === 'shields');
    const coolerPool: PipPoolItem | undefined = updatedPools.find((p: PipPoolItem) => p.id === 'coolers');
    const lifePool: PipPoolItem | undefined = updatedPools.find((p: PipPoolItem) => p.id === 'life_support');

    const alerts: string[] = [];
    if (shieldPool && !shieldPool.powered) {
      alerts.push('SHIELDS_OFFLINE');
    }
    if (coolerPool && !coolerPool.powered) {
      alerts.push('COOLERS_OFFLINE');
    }
    if (lifePool && !lifePool.powered) {
      alerts.push('LIFE_SUPPORT_LOW');
    }
    if (updatedPools.some((p: PipPoolItem) => p.tempPct >= 75)) {
      alerts.push('COMPONENT_TEMP_HIGH');
    }
    if (this.frame.engineering.fusesOk < this.frame.engineering.fusesTotal) {
      alerts.push('FUSE_BLOWN');
    }

    const extraShield: number = shieldPool ? Math.max(0, shieldPool.current - shieldPool.baseRequired) : 0;
    const shieldState: string = (shieldPool && !shieldPool.powered)
      ? 'OFFLINE'
      : (this.frame.defense.shieldPct < 35 ? 'DAMAGED' : (this.frame.defense.shieldPct < 99 ? 'CHARGING' : 'ONLINE'));

    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      mode: this.frame.mode,
      ship: this.frame.ship,
      flight: this.frame.flight,
      defense: {
        shieldPct: this.frame.defense.shieldPct,
        shieldRegenPctPerSec: (shieldPool && shieldPool.powered) ? (1.4 + extraShield * 1.9) : 0,
        shieldState: shieldState,
        armorPct: this.frame.defense.armorPct,
        hullPct: this.frame.defense.hullPct
      },
      power: {
        totalBudget: this.frame.power.totalBudget,
        usedBudget: newUsed,
        pool: updatedPools
      },
      engineering: {
        fusesOk: this.frame.engineering.fusesOk,
        fusesTotal: this.frame.engineering.fusesTotal,
        coolantTempPct: this.frame.engineering.coolantTempPct,
        powerDrawPct: Math.round((newUsed / this.frame.power.totalBudget) * 100),
        alerts: alerts
      },
      vitals: this.frame.vitals
    };
    this.lastFeedback = `[DEBUG] ${poolFound.label} → ${target}/${poolFound.max} 格`;
  }

  private handleDebugCycleShip(): void {
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.triggerAction('cycle_ship');
      return;
    }
    this.debugShipIdx = (this.debugShipIdx + 1) % 3;
    this.frame = createDebugShipFrame(this.debugShipIdx);
    this.lastFeedback = `[DEBUG] 已切换舰船：${this.frame.ship.name}（${this.frame.power.pool.length} 配件，总预算 ${this.frame.power.totalBudget}）`;
  }

  private handleDebugCycleMode(): void {
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.triggerAction('cycle_mode');
      return;
    }
    const idx: number = DEBUG_MODES.indexOf(this.frame.mode);
    const nextMode: string = DEBUG_MODES[(idx + 1) % DEBUG_MODES.length];
    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      mode: nextMode,
      ship: this.frame.ship,
      flight: this.frame.flight,
      defense: this.frame.defense,
      power: this.frame.power,
      engineering: this.frame.engineering,
      vitals: this.frame.vitals
    };
    this.lastFeedback = `[DEBUG] 场景切换：${nextMode}`;
  }

  private handleDebugHit(): void {
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.triggerAction('simulate_hit');
      return;
    }
    const nextShield: number = Math.max(0, this.frame.defense.shieldPct - 24);
    const nextArmor: number = nextShield < 20 ? Math.max(0, this.frame.defense.armorPct - 6.5) : this.frame.defense.armorPct;
    const nextFuses: number = (nextShield < 20 && this.frame.engineering.fusesOk > 1)
      ? this.frame.engineering.fusesOk - 1
      : this.frame.engineering.fusesOk;
    const alerts: string[] = this.frame.engineering.alerts.slice();
    if (nextFuses < this.frame.engineering.fusesTotal && alerts.indexOf('FUSE_BLOWN') === -1) {
      alerts.push('FUSE_BLOWN');
    }
    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      mode: this.frame.mode,
      ship: this.frame.ship,
      flight: this.frame.flight,
      defense: {
        shieldPct: nextShield,
        shieldRegenPctPerSec: this.frame.defense.shieldRegenPctPerSec,
        shieldState: nextShield < 35 ? 'DAMAGED' : 'CHARGING',
        armorPct: nextArmor,
        hullPct: this.frame.defense.hullPct
      },
      power: this.frame.power,
      engineering: {
        fusesOk: nextFuses,
        fusesTotal: this.frame.engineering.fusesTotal,
        coolantTempPct: this.frame.engineering.coolantTempPct,
        powerDrawPct: this.frame.engineering.powerDrawPct,
        alerts: alerts
      },
      vitals: this.frame.vitals
    };
    this.lastFeedback = `[DEBUG] 模拟受击 · 护盾 ${nextShield.toFixed(1)}%`;
  }

  private handleDebugRepair(): void {
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.triggerAction('repair_fuse');
      return;
    }
    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      mode: this.frame.mode,
      ship: this.frame.ship,
      flight: this.frame.flight,
      defense: {
        shieldPct: 100,
        shieldRegenPctPerSec: this.frame.defense.shieldRegenPctPerSec,
        shieldState: 'ONLINE',
        armorPct: Math.min(100, this.frame.defense.armorPct + 8),
        hullPct: this.frame.defense.hullPct
      },
      power: this.frame.power,
      engineering: {
        fusesOk: this.frame.engineering.fusesTotal,
        fusesTotal: this.frame.engineering.fusesTotal,
        coolantTempPct: this.frame.engineering.coolantTempPct,
        powerDrawPct: this.frame.engineering.powerDrawPct,
        alerts: this.frame.engineering.alerts.filter((a: string) => a !== 'FUSE_BLOWN')
      },
      vitals: this.frame.vitals
    };
    this.lastFeedback = '[DEBUG] 已复位保险丝并恢复护盾';
  }

  private statusDotColor(): string {
    if (this.connStatus === 'CONNECTED') {
      return '#22D3EE';
    }
    if (this.connStatus === 'CONNECTING') {
      return '#F59E0B';
    }
    if (this.connStatus === 'ERROR') {
      return '#EF4444';
    }
    return '#475569';
  }

  private shieldColor(): string {
    if (this.frame.defense.shieldState === 'OFFLINE' || this.frame.defense.shieldState === 'DAMAGED') {
      return '#F87171';
    }
    if (this.frame.defense.shieldState === 'CHARGING') {
      return '#F59E0B';
    }
    return '#22D3EE';
  }

  @Builder
  TopBar() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Image($r('app.media.foreground'))
          .width(26)
          .height(26)
          .borderRadius(6)
          .backgroundColor('#000000')

        Column({ space: 1 }) {
          Text('STARDECK')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .letterSpacing(1.2)
          Text(`${this.frame.ship.name} · ${this.frame.mode}`)
            .fontSize(11)
            .fontColor('#64748B')
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Button('DEBUG')
          .height(28)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .padding({ left: 10, right: 10 })
          .fontColor(this.debugMode ? '#000000' : '#94A3B8')
          .backgroundColor(this.debugMode ? '#F59E0B' : '#11161F')
          .borderRadius(10)
          .onClick(() => {
            this.toggleDebugMode();
          })

        Row({ space: 5 }) {
          Circle({ width: 7, height: 7 })
            .fill(this.statusDotColor())
          Text(this.connStatus === 'CONNECTED' ? this.sourceName.toUpperCase() : 'IP')
            .fontSize(11)
            .fontColor('#CBD5E1')
        }
        .padding({ left: 8, right: 8, top: 5, bottom: 5 })
        .backgroundColor('#11161F')
        .borderRadius(10)
        .onClick(() => {
          this.showSettings = !this.showSettings;
        })

        Button(this.connStatus === 'CONNECTED' ? '断开' : '连接')
          .height(28)
          .fontSize(11)
          .padding({ left: 10, right: 10 })
          .fontColor(this.connStatus === 'CONNECTED' ? '#E2E8F0' : '#000000')
          .backgroundColor(this.connStatus === 'CONNECTED' ? '#1E293B' : '#FFFFFF')
          .borderRadius(10)
          .onClick(() => {
            if (!this.client) {
              return;
            }
            if (this.connStatus === 'CONNECTED') {
              this.client.disconnect();
            } else {
              this.client.connect(this.bridgeUrl);
            }
          })
      }
      .width('100%')

      if (this.showSettings) {
        Row({ space: 8 }) {
          TextInput({ placeholder: 'ws://PC-IP:29430/ws', text: this.bridgeUrl })
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .fontColor('#FFFFFF')
            .placeholderColor('#64748B')
            .backgroundColor('#0F141D')
            .borderRadius(10)
            .onChange((val: string) => {
              this.bridgeUrl = val;
            })
        }
        .width('100%')
      }

      if (this.debugMode) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
          Button('切换测试船')
            .height(28)
            .fontSize(11)
            .fontColor('#FDE68A')
            .backgroundColor('#1F1910')
            .borderRadius(8)
            .border({ width: 1, color: '#78350F' })
            .margin({ right: 6, bottom: 4 })
            .onClick(() => {
              this.handleDebugCycleShip();
            })

          Button('切换场景')
            .height(28)
            .fontSize(11)
            .fontColor('#FDE68A')
            .backgroundColor('#1F1910')
            .borderRadius(8)
            .border({ width: 1, color: '#78350F' })
            .margin({ right: 6, bottom: 4 })
            .onClick(() => {
              this.handleDebugCycleMode();
            })

          Button('模拟受击')
            .height(28)
            .fontSize(11)
            .fontColor('#FCA5A5')
            .backgroundColor('#211114')
            .borderRadius(8)
            .border({ width: 1, color: '#7F1D1D' })
            .margin({ right: 6, bottom: 4 })
            .onClick(() => {
              this.handleDebugHit();
            })

          Button('复位保险丝')
            .height(28)
            .fontSize(11)
            .fontColor('#A5F3FC')
            .backgroundColor('#0C1E26')
            .borderRadius(8)
            .border({ width: 1, color: '#155E75' })
            .margin({ right: 6, bottom: 4 })
            .onClick(() => {
              this.handleDebugRepair();
            })
        }
        .width('100%')
      }

      Text(this.lastFeedback)
        .fontSize(11)
        .fontColor('#64748B')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 10 })
    .backgroundColor('#05070A')
    .border({ width: { bottom: 1 }, color: '#141A24' })
  }

  @Builder
  FlightAndDefenseCard() {
    Column({ space: 14 }) {
      Row() {
        Text('DEFENSE & FLIGHT · 舰况')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E2E8F0')
          .letterSpacing(0.8)
        Blank()
        Text(`${this.frame.flight.masterMode}${this.frame.flight.coupled ? ' · CPL' : ' · DEC'}`)
          .fontSize(11)
          .fontColor('#FFFFFF')
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor('#141A24')
          .borderRadius(8)
      }
      .width('100%')

      Row({ space: 12 }) {
        Column({ space: 6 }) {
          Row() {
            Text('SHIELD')
              .fontSize(11)
              .fontColor('#94A3B8')
            Blank()
            Text(this.frame.defense.shieldState)
              .fontSize(10)
              .fontColor(this.shieldColor())
          }
          .width('100%')
          Text(`${this.frame.defense.shieldPct.toFixed(1)}%`)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Progress({ value: this.frame.defense.shieldPct, total: 100, type: ProgressType.Linear })
            .color(this.shieldColor())
            .backgroundColor('#141B26')
            .style({ strokeWidth: 6 })
          Text(`+${this.frame.defense.shieldRegenPctPerSec.toFixed(1)}%/s`)
            .fontSize(10)
            .fontColor('#64748B')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding(12)
        .backgroundColor('#090C12')
        .borderRadius(12)

        Column({ space: 6 }) {
          Row() {
            Text('ARMOR')
              .fontSize(11)
              .fontColor('#94A3B8')
            Blank()
            Text(`FUSE ${this.frame.engineering.fusesOk}/${this.frame.engineering.fusesTotal}`)
              .fontSize(10)
              .fontColor(this.frame.engineering.fusesOk < this.frame.engineering.fusesTotal ? '#F59E0B' : '#94A3B8')
          }
          .width('100%')
          Text(`${this.frame.defense.armorPct.toFixed(1)}%`)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Progress({ value: this.frame.defense.armorPct, total: 100, type: ProgressType.Linear })
            .color('#FFFFFF')
            .backgroundColor('#141B26')
            .style({ strokeWidth: 6 })
          Text(`HULL ${this.frame.defense.hullPct.toFixed(0)}%`)
            .fontSize(10)
            .fontColor('#64748B')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding(12)
        .backgroundColor('#090C12')
        .borderRadius(12)
      }
      .width('100%')

      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('SPEED')
            .fontSize(10)
            .fontColor('#64748B')
          Text(`${this.frame.flight.speedMps.toFixed(0)}`)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text('m/s')
            .fontSize(10)
            .fontColor('#64748B')
        }
        .layoutWeight(1)
        .padding(10)
        .backgroundColor('#090C12')
        .borderRadius(10)

        Column({ space: 2 }) {
          Text('ALT')
            .fontSize(10)
            .fontColor('#64748B')
          Text(`${this.frame.flight.altitudeM.toFixed(0)}`)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text('m')
            .fontSize(10)
            .fontColor('#64748B')
        }
        .layoutWeight(1)
        .padding(10)
        .backgroundColor('#090C12')
        .borderRadius(10)

        Column({ space: 2 }) {
          Text(this.frame.flight.qtActive ? 'QT ETA' : 'QT FUEL')
            .fontSize(10)
            .fontColor(this.frame.flight.qtActive ? '#22D3EE' : '#64748B')
          Text(this.frame.flight.qtActive
            ? `${this.frame.flight.qtCountdownSec.toFixed(0)}s`
            : `${this.frame.flight.quantumPct.toFixed(0)}%`)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.frame.flight.qtActive ? '#22D3EE' : '#FFFFFF')
          Text(`HYD ${this.frame.flight.hydrogenPct.toFixed(0)}%`)
            .fontSize(10)
            .fontColor('#64748B')
        }
        .layoutWeight(1)
        .padding(10)
        .backgroundColor('#090C12')
        .borderRadius(10)
      }
      .width('100%')

      if (this.frame.engineering.alerts.length > 0) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
          ForEach(this.frame.engineering.alerts, (alert: string) => {
            Text(alert)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor('#F59E0B')
              .borderRadius(6)
              .margin({ right: 6, bottom: 4 })
          }, (alert: string) => alert)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#0D1118')
    .borderRadius(18)
    .border({ width: 1, color: '#1B2330' })
  }

  @Builder
  ActionsCard() {
    Column({ space: 12 }) {
      Row() {
        Text('ACTIONS · 控制台')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E2E8F0')
          .letterSpacing(0.8)
        Blank()
        Text(`${this.actions.length} 项可用`)
          .fontSize(11)
          .fontColor('#64748B')
      }
      .width('100%')

      if (this.actions.length === 0) {
        Text('连接 Bridge 后将按官方 ListTriggerableActions 白名单动态加载按钮。')
          .fontSize(12)
          .fontColor('#64748B')
          .width('100%')
          .padding(12)
          .backgroundColor('#090C12')
          .borderRadius(12)
      } else {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
          ForEach(this.actions, (act: ActionItem) => {
            Button(act.label)
              .height(44)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(act.enabled ? '#FFFFFF' : '#475569')
              .backgroundColor(act.enabled ? '#141B26' : '#0B0F15')
              .borderRadius(12)
              .border({ width: 1, color: act.enabled ? '#2A3548' : '#151B24' })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                if (act.enabled && this.client) {
                  this.client.triggerAction(act.id);
                }
              })
          }, (act: ActionItem) => act.id)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#0D1118')
    .borderRadius(18)
    .border({ width: 1, color: '#1B2330' })
  }

  build() {
    Column() {
      this.TopBar()

      Scroll() {
        Column({ space: 14 }) {
          if (this.isUnfoldedWide) {
            // FoldS Unfolded: Dual-pane Cockpit MFD layout
            Row({ space: 14 }) {
              Column({ space: 14 }) {
                this.FlightAndDefenseCard()
                this.ActionsCard()
              }
              .layoutWeight(1)

              Column({ space: 14 }) {
                PowerPipsPanel({
                  pools: this.frame.power.pool,
                  totalBudget: this.frame.power.totalBudget,
                  usedBudget: this.frame.power.usedBudget,
                  canControl: this.directPipControl || this.debugMode,
                  isDebugMode: this.debugMode,
                  onSetPip: (poolId: string, target: number) => {
                    this.handleSetPip(poolId, target);
                  },
                  onAdjustPip: (poolId: string, delta: number) => {
                    this.handleAdjustPip(poolId, delta);
                  }
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          } else {
            // FoldS Folded: Single-column compact deck
            this.FlightAndDefenseCard()
            PowerPipsPanel({
              pools: this.frame.power.pool,
              totalBudget: this.frame.power.totalBudget,
              usedBudget: this.frame.power.usedBudget,
              canControl: this.directPipControl || this.debugMode,
              isDebugMode: this.debugMode,
              onSetPip: (poolId: string, target: number) => {
                this.handleSetPip(poolId, target);
              },
              onAdjustPip: (poolId: string, delta: number) => {
                this.handleAdjustPip(poolId, delta);
              }
            })
            this.ActionsCard()
          }
        }
        .width('100%')
        .padding(16)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w: number = Number(newVal.width);
      this.isUnfoldedWide = w >= 640;
    })
  }
}
