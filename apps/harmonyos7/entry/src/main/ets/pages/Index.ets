import {
  ActionResultMessage,
  createDefaultFrame,
  HelloMessage,
  PipPoolItem,
  PowerBoolState,
  TelemetryFrame
} from '../models/TelemetryModels';
import { TelemetryClient } from '../services/TelemetryClient';
import { PowerPipsPanel } from '../components/PowerPipsPanel';
import { SegmentedHudBar, ShieldWireframeGauge, SpeedArcGauge } from '../components/CockpitGauges';

@Entry
@Component
struct Index {
  @State bridgeUrl: string = 'ws://127.0.0.1:29430/ws';
  @State showSettings: boolean = false;
  @State showDebug: boolean = false;
  @State connStatus: string = 'DISCONNECTED';
  @State sourceName: string = 'offline';
  @State powerGridControl: boolean = true;
  @State activePage: string = 'mfd'; // 'mfd' | 'power' | 'foot'
  @State isLandscape: boolean = true;
  @State lastFeedback: string = '';
  @State frame: TelemetryFrame = createDefaultFrame();
  @State flashPhase: boolean = false;

  private client: TelemetryClient | null = null;
  private flashTimer: number = -1;
  private lastLocomotion: string = 'SEATED';

  aboutToAppear(): void {
    this.flashTimer = setInterval(() => {
      this.flashPhase = !this.flashPhase;
    }, 520);

    this.client = new TelemetryClient({
      onStatusChange: (status: string, detail: string) => {
        this.connStatus = status;
        if (status === 'CONNECTED') {
          this.lastFeedback = `LINK OK ${detail}`;
        } else if (status === 'ERROR') {
          this.lastFeedback = `LINK ERR ${detail}`;
        } else if (status === 'DISCONNECTED') {
          this.sourceName = 'offline';
          this.powerGridControl = true;
        }
      },
      onHello: (hello: HelloMessage) => {
        this.sourceName = hello.source;
        this.powerGridControl = hello.capabilities.powerGridControl;
        this.lastFeedback = `${hello.source.toUpperCase()} v${hello.protocolVersion} · ${hello.streamHz}Hz`;
      },
      onTelemetry: (nextFrame: TelemetryFrame) => {
        this.frame = nextFrame;
        // Auto-switch between Ship MFD and ON-FOOT when player enters/leaves seat
        const loc: string = nextFrame.actor.locomotion;
        if (loc !== this.lastLocomotion) {
          this.lastLocomotion = loc;
          if (loc === 'ON_FOOT' || loc === 'EVA') {
            this.activePage = 'foot';
          } else if (loc === 'SEATED' && this.activePage === 'foot') {
            this.activePage = 'mfd';
          }
        }
      },
      onActionResult: (result: ActionResultMessage) => {
        if (!result.ok) {
          this.lastFeedback = `${result.actionId}: ${result.message}`;
        }
      }
    });
  }

  aboutToDisappear(): void {
    if (this.flashTimer !== -1) {
      clearInterval(this.flashTimer);
      this.flashTimer = -1;
    }
    if (this.client) {
      this.client.disconnect();
    }
  }

  private lampBorderTop(status: string): string {
    if (status === 'NOMINAL') {
      return '#33C784';
    }
    if (status === 'MINOR_FLASHING') {
      return this.flashPhase ? '#E89A2C' : '#5E3D0F';
    }
    if (status === 'MINOR_ON') {
      return '#E89A2C';
    }
    if (status === 'MAJOR_FLASHING') {
      return this.flashPhase ? '#FF5D66' : '#5A1318';
    }
    if (status === 'MAJOR_ON') {
      return '#DF3E47';
    }
    return '#2A3F4E';
  }

  private lampBg(status: string): string {
    if (status === 'NOMINAL') {
      return '#0B2119';
    }
    if (status === 'MINOR_FLASHING') {
      return this.flashPhase ? '#332006' : '#160E03';
    }
    if (status === 'MINOR_ON') {
      return '#261805';
    }
    if (status === 'MAJOR_FLASHING') {
      return this.flashPhase ? '#4A1015' : '#1B0608';
    }
    if (status === 'MAJOR_ON') {
      return '#340B0F';
    }
    return '#060C12';
  }

  private lampText(status: string): string {
    if (status === 'NOMINAL') {
      return '#6CE3AA';
    }
    if (status === 'MINOR_FLASHING' || status === 'MINOR_ON') {
      return '#F6BC66';
    }
    if (status === 'MAJOR_FLASHING' || status === 'MAJOR_ON') {
      return '#FFE4E6';
    }
    return '#415A6B';
  }

  private masterModeColor(): string {
    if (this.frame.vehicle.masterMode === 'NAV') {
      return '#33C784';
    }
    if (this.frame.vehicle.masterMode === 'STEALTH') {
      return '#E89A2C';
    }
    return '#2DC4E4';
  }

  private handleAction(actionId: string, holdMs: number = 0): void {
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.triggerAction(actionId, holdMs);
      return;
    }
    // Offline interactive preview updates so FoldS works even without PC connected
    const v = this.frame.vehicle;
    let nextGear: string = v.gearState;
    let nextVtol: string = v.vtolState;
    let nextLights: boolean = v.lightsOn;
    let nextDoors: boolean = v.doorsOpen;
    let nextLocked: boolean = v.doorsLocked;
    let nextMode: string = v.masterMode;
    let nextQtState: string = v.quantum.state;
    let nextSpool: number = v.quantum.spoolPct;
    let nextCalib: number = v.quantum.calibrationPct;
    let nextMisl: string = this.frame.annunciators.misl;
    let nextHit: string = this.frame.annunciators.hit;
    let nextFaces: number[] = v.shields.facesPct.slice();
    let nextCpl: boolean = v.ifcs.coupled;
    let nextEsp: boolean = v.ifcs.esp;
    let nextGSafe: boolean = v.ifcs.gSafe;
    let nextCruise: boolean = v.ifcs.cruise;
    let nextLim: boolean = v.ifcs.speedLimiter;
    let nextProx: boolean = v.ifcs.proximityAssist;
    let nextNv: boolean = v.ifcs.nightVision;

    if (actionId === 'toggle_gear') {
      nextGear = v.gearState === 'RETRACTED' ? 'DEPLOYED' : 'RETRACTED';
    } else if (actionId === 'toggle_vtol') {
      nextVtol = v.vtolState === 'RETRACTED' ? 'DEPLOYED' : 'RETRACTED';
    } else if (actionId === 'toggle_lights') {
      nextLights = !v.lightsOn;
    } else if (actionId === 'toggle_nv') {
      nextNv = !v.ifcs.nightVision;
    } else if (actionId === 'toggle_doors') {
      nextDoors = !v.doorsOpen;
    } else if (actionId === 'toggle_lock') {
      nextLocked = !v.doorsLocked;
    } else if (actionId === 'cycle_master_mode') {
      nextMode = v.masterMode === 'SCM' ? 'NAV' : (v.masterMode === 'NAV' ? 'STEALTH' : 'SCM');
    } else if (actionId === 'toggle_coupled') {
      nextCpl = !v.ifcs.coupled;
    } else if (actionId === 'toggle_esp') {
      nextEsp = !v.ifcs.esp;
    } else if (actionId === 'toggle_g_safe') {
      nextGSafe = !v.ifcs.gSafe;
    } else if (actionId === 'toggle_cruise') {
      nextCruise = !v.ifcs.cruise;
    } else if (actionId === 'toggle_speed_limiter') {
      nextLim = !v.ifcs.speedLimiter;
    } else if (actionId === 'toggle_proximity') {
      nextProx = !v.ifcs.proximityAssist;
    } else if (actionId === 'cycle_qt') {
      if (nextQtState === 'OFF') {
        nextQtState = 'IDLE'; nextSpool = 0; nextCalib = 0;
      } else if (nextQtState === 'IDLE') {
        nextQtState = 'ALIGNING'; nextSpool = 78; nextCalib = 64;
      } else if (nextQtState === 'ALIGNING') {
        nextQtState = 'TRAVELING'; nextSpool = 100; nextCalib = 100;
      } else if (nextQtState === 'TRAVELING') {
        nextQtState = 'COOLDOWN'; nextSpool = 20; nextCalib = 0;
      } else {
        nextQtState = 'OFF'; nextSpool = 0; nextCalib = 0;
      }
    } else if (actionId === 'toggle_missile') {
      nextMisl = nextMisl === 'MAJOR_FLASHING' ? 'OFF' : 'MAJOR_FLASHING';
    } else if (actionId === 'simulate_hit') {
      nextHit = nextHit === 'MAJOR_FLASHING' ? 'OFF' : 'MAJOR_FLASHING';
      if (nextFaces.length > 0) {
        nextFaces[0] = nextFaces[0] > 40 ? nextFaces[0] - 28 : 94;
      }
    } else if (actionId === 'v_invoke_ping') {
      this.lastFeedback = 'PING SENT';
    }

    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      annunciators: {
        pwr: this.frame.annunciators.pwr,
        wpn: this.frame.annunciators.wpn,
        thr: this.frame.annunciators.thr,
        shld: nextHit === 'MAJOR_FLASHING' ? 'MAJOR_FLASHING' : this.frame.annunciators.shld,
        cool: this.frame.annunciators.cool,
        qdrv: nextQtState === 'OFF' ? 'OFF' : (nextQtState === 'COOLDOWN' ? 'MINOR_ON' : 'NOMINAL'),
        radr: this.frame.annunciators.radr,
        prox: this.frame.annunciators.prox,
        hit: nextHit,
        misl: nextMisl
      },
      vehicle: {
        name: v.name,
        manufacturer: v.manufacturer,
        healthPct: v.healthPct,
        lightsOn: nextLights,
        doorsOpen: nextDoors,
        doorsLocked: nextLocked,
        masterMode: nextMode,
        masterModeSpooled: v.masterModeSpooled,
        gearState: nextGear,
        vtolState: nextVtol,
        flight: v.flight,
        ifcs: {
          coupled: nextCpl,
          esp: nextEsp,
          gSafe: nextGSafe,
          cruise: nextCruise,
          speedLimiter: nextLim,
          proximityAssist: nextProx,
          nightVision: nextNv
        },
        quantum: {
          state: nextQtState,
          spoolPct: nextSpool,
          calibrationPct: nextCalib,
          destination: nextQtState === 'OFF' ? '' : 'DAYMAR · OM-4',
          etaSec: v.quantum.etaSec,
          remainingDistanceM: v.quantum.remainingDistanceM
        },
        shields: {
          levelPct: nextFaces.reduce((a: number, b: number) => a + b, 0) / nextFaces.length,
          facesPct: nextFaces
        },
        powerBool: v.powerBool
      },
      weapons: this.frame.weapons,
      powerGrid: this.frame.powerGrid,
      actor: this.frame.actor
    };
  }

  private getPowerBool(key: string): boolean {
    const p: PowerBoolState = this.frame.vehicle.powerBool;
    if (key === 'powerplants') return p.powerplants;
    if (key === 'engines') return p.engines;
    if (key === 'weapons') return p.weapons;
    if (key === 'coolers') return p.coolers;
    if (key === 'lifeSupport') return p.lifeSupport;
    if (key === 'gravityGenerators') return p.gravityGenerators;
    if (key === 'sensors') return p.sensors;
    if (key === 'shieldGenerators') return p.shieldGenerators;
    return p.shieldEmitters;
  }

  private handleTogglePowerBool(key: string): void {
    const nextVal: boolean = !this.getPowerBool(key);
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.setPowerBool(key, nextVal);
      return;
    }
    const p: PowerBoolState = this.frame.vehicle.powerBool;
    const nextBool: PowerBoolState = {
      powerplants: key === 'powerplants' ? nextVal : p.powerplants,
      engines: key === 'engines' ? nextVal : p.engines,
      weapons: key === 'weapons' ? nextVal : p.weapons,
      coolers: key === 'coolers' ? nextVal : p.coolers,
      lifeSupport: key === 'lifeSupport' ? nextVal : p.lifeSupport,
      gravityGenerators: key === 'gravityGenerators' ? nextVal : p.gravityGenerators,
      sensors: key === 'sensors' ? nextVal : p.sensors,
      shieldGenerators: key === 'shieldGenerators' ? nextVal : p.shieldGenerators,
      shieldEmitters: key === 'shieldEmitters' ? nextVal : p.shieldEmitters
    };
    const v = this.frame.vehicle;
    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      annunciators: {
        pwr: nextBool.powerplants ? 'NOMINAL' : 'OFF',
        wpn: nextBool.weapons ? 'NOMINAL' : 'OFF',
        thr: nextBool.engines ? 'NOMINAL' : 'OFF',
        shld: nextBool.shieldGenerators ? 'NOMINAL' : 'OFF',
        cool: nextBool.coolers ? 'NOMINAL' : 'MINOR_FLASHING',
        qdrv: this.frame.annunciators.qdrv,
        radr: nextBool.sensors ? 'NOMINAL' : 'OFF',
        prox: this.frame.annunciators.prox,
        hit: this.frame.annunciators.hit,
        misl: this.frame.annunciators.misl
      },
      vehicle: {
        name: v.name, manufacturer: v.manufacturer, healthPct: v.healthPct,
        lightsOn: v.lightsOn, doorsOpen: v.doorsOpen, doorsLocked: v.doorsLocked,
        masterMode: v.masterMode, masterModeSpooled: v.masterModeSpooled,
        gearState: v.gearState, vtolState: v.vtolState,
        flight: v.flight, ifcs: v.ifcs, quantum: v.quantum, shields: v.shields,
        powerBool: nextBool
      },
      weapons: {
        presetName: this.frame.weapons.presetName,
        readyCount: nextBool.weapons ? this.frame.weapons.totalCount : 0,
        totalCount: this.frame.weapons.totalCount,
        gimbalsLocked: this.frame.weapons.gimbalsLocked,
        decoyCount: this.frame.weapons.decoyCount,
        noiseCount: this.frame.weapons.noiseCount
      },
      powerGrid: this.frame.powerGrid,
      actor: this.frame.actor
    };
  }

  private handleAdjustPip(poolId: string, delta: number): void {
    let usedOther: number = 0;
    let found: PipPoolItem | null = null;
    for (let i = 0; i < this.frame.powerGrid.pool.length; i++) {
      const p: PipPoolItem = this.frame.powerGrid.pool[i];
      if (p.id === poolId) {
        found = p;
      } else {
        usedOther += p.current;
      }
    }
    if (!found) {
      return;
    }
    const target: number = found.current + delta;
    if (target < 0 || target > found.max) {
      return;
    }
    if (this.connStatus === 'CONNECTED' && this.client) {
      if (this.powerGridControl) {
        this.client.setPip(poolId, target);
      }
      return;
    }
    if (usedOther + target > this.frame.powerGrid.totalBudget) {
      return;
    }
    const updated: PipPoolItem[] = this.frame.powerGrid.pool.map((p: PipPoolItem): PipPoolItem => {
      if (p.id !== poolId) {
        return p;
      }
      return {
        id: p.id, label: p.label, short: p.short,
        current: target, baseRequired: p.baseRequired, max: p.max,
        powered: target >= p.baseRequired
      };
    });
    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      annunciators: this.frame.annunciators,
      vehicle: this.frame.vehicle,
      weapons: this.frame.weapons,
      powerGrid: {
        totalBudget: this.frame.powerGrid.totalBudget,
        usedBudget: usedOther + target,
        pool: updated
      },
      actor: this.frame.actor
    };
  }

  @Builder
  PanelHeader(title: string, rightText: string, rightColor: string = '#A6E0ED') {
    Row() {
      Row({ space: 6 }) {
        Row().width(4).height(12).backgroundColor('#2DC4E4')
        Text(title)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor('#69CFE6')
          .letterSpacing(1.2)
      }
      Blank()
      Text(rightText)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(rightColor)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .backgroundColor('#0A1A26')
    .border({ width: { bottom: 1 }, color: '#1A3F54' })
  }

  @Builder
  LampBox(label: string, status: string) {
    Text(label)
      .layoutWeight(1)
      .height(28)
      .fontSize(11)
      .fontWeight(FontWeight.Bold)
      .letterSpacing(1.0)
      .textAlign(TextAlign.Center)
      .fontColor(this.lampText(status))
      .backgroundColor(this.lampBg(status))
      .border({
        width: { top: 2.5, left: 1, right: 1, bottom: 1 },
        color: this.lampBorderTop(status)
      })
  }

  @Builder
  TopHeader() {
    Column({ space: 5 }) {
      Row({ space: 8 }) {
        if (this.activePage === 'foot') {
          Text('// BIO')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#2DC4E4')
          Text('ON-FOOT / EVA')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#D8F5FC')
            .letterSpacing(1.2)
          Text(this.frame.actor.breathable ? 'BREATHABLE' : 'SUIT ONLY')
            .fontSize(9)
            .fontColor(this.frame.actor.breathable ? '#6CE3AA' : '#F6BC66')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(this.frame.actor.breathable ? '#0B2119' : '#261805')
            .border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: this.frame.actor.breathable ? '#33C784' : '#E89A2C' })
          if (this.frame.actor.armisticeZone) {
            Text('ARMISTICE')
              .fontSize(9)
              .fontColor('#6CE3AA')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor('#0B2119')
              .border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: '#33C784' })
          }
        } else {
          Text(`// ${this.frame.vehicle.manufacturer}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#2DC4E4')
          Text(this.frame.vehicle.name)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#D8F5FC')
            .letterSpacing(1.2)
            .maxLines(1)
        }

        Blank()

        Text(`CS ${this.frame.actor.crimeStat}`)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.frame.actor.crimeStat > 0 ? '#DF3E47' : '#33C784')

        if (this.activePage !== 'foot') {
          Text(`${this.frame.vehicle.masterMode}${this.frame.vehicle.masterModeSpooled ? ' · RDY' : ' · SPL'}`)
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.masterModeColor())
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#081824')
            .border({ width: 1, color: this.masterModeColor() })
            .onClick(() => {
              this.handleAction('cycle_master_mode');
            })
        }

        Text('DBG')
          .fontSize(9.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.showDebug ? '#000000' : '#7FA7B8')
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor(this.showDebug ? '#E89A2C' : '#0B1722')
          .border({ width: 1, color: this.showDebug ? '#E89A2C' : '#1E4357' })
          .onClick(() => {
            this.showDebug = !this.showDebug;
          })

        Text(this.connStatus === 'CONNECTED' ? this.sourceName.toUpperCase() : 'LINK')
          .fontSize(9.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.connStatus === 'CONNECTED' ? '#6CE3AA' : '#89C2D4')
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#0B1722')
          .border({ width: 1, color: this.connStatus === 'CONNECTED' ? '#33C784' : '#24526B' })
          .onClick(() => {
            this.showSettings = !this.showSettings;
          })
      }
      .width('100%')

      if (this.activePage !== 'foot') {
        Row({ space: 4 }) {
          this.LampBox('PWR', this.frame.annunciators.pwr)
          this.LampBox('WPN', this.frame.annunciators.wpn)
          this.LampBox('THR', this.frame.annunciators.thr)
          this.LampBox('SHLD', this.frame.annunciators.shld)
          this.LampBox('COOL', this.frame.annunciators.cool)
          this.LampBox('QDRV', this.frame.annunciators.qdrv)
          this.LampBox('RADR', this.frame.annunciators.radr)
          this.LampBox('PROX', this.frame.annunciators.prox)
          this.LampBox('HIT', this.frame.annunciators.hit)
          this.LampBox('MISL', this.frame.annunciators.misl)
        }
        .width('100%')
      }

      if (this.showSettings) {
        Row({ space: 6 }) {
          TextInput({ placeholder: 'ws://PC-IP:29430/ws', text: this.bridgeUrl })
            .layoutWeight(1)
            .height(30)
            .fontSize(12)
            .fontColor('#D8F5FC')
            .placeholderColor('#4B7287')
            .backgroundColor('#040B12')
            .borderRadius(0)
            .border({ width: 1, color: '#24526B' })
            .onChange((val: string) => {
              this.bridgeUrl = val;
            })
          Button(this.connStatus === 'CONNECTED' ? '断开' : '连接')
            .height(30)
            .fontSize(11)
            .fontColor('#E0F7FC')
            .backgroundColor('#123548')
            .borderRadius(0)
            .border({ width: 1, color: '#2DC4E4' })
            .onClick(() => {
              if (!this.client) return;
              if (this.connStatus === 'CONNECTED') {
                this.client.disconnect();
              } else {
                this.client.connect(this.bridgeUrl);
              }
            })
        }
        .width('100%')
      }

      if (this.showDebug) {
        Row({ space: 6 }) {
          Button('QT DEMO').height(24).fontSize(9.5).borderRadius(0).backgroundColor('#1A2D3C').fontColor('#BCECF7')
            .onClick(() => this.handleAction('cycle_qt'))
          Button('MISL DEMO').height(24).fontSize(9.5).borderRadius(0).backgroundColor('#311216').fontColor('#FFA8AD')
            .onClick(() => this.handleAction('toggle_missile'))
          Button('HIT DEMO').height(24).fontSize(9.5).borderRadius(0).backgroundColor('#2B1B08').fontColor('#F6BC66')
            .onClick(() => this.handleAction('simulate_hit'))
          if (this.connStatus === 'CONNECTED') {
            Button('SHIP').height(24).fontSize(9.5).borderRadius(0).backgroundColor('#1A2D3C').fontColor('#BCECF7')
              .onClick(() => this.handleAction('cycle_ship'))
          }
          if (this.lastFeedback.length > 0) {
            Text(this.lastFeedback).fontSize(9.5).fontColor('#5D92A6').layoutWeight(1).maxLines(1)
          }
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  @Builder
  FlightCard() {
    Column() {
      this.PanelHeader('FLIGHT / 飞行仪表', `HDG ${Math.round(this.frame.vehicle.flight.headingDeg)}°`)
      Column({ space: 8 }) {
        // Aviation compass heading tape
        Row() {
          Text(`${Math.round((this.frame.vehicle.flight.headingDeg + 340) % 360)}`).fontSize(11).fontColor('#3C6478')
          Blank()
          Text(`${Math.round((this.frame.vehicle.flight.headingDeg + 350) % 360)}`).fontSize(11).fontColor('#528096')
          Blank()
          Text(`▼ ${Math.round(this.frame.vehicle.flight.headingDeg)}°`).fontSize(12).fontWeight(FontWeight.Bold).fontColor('#2DC4E4')
          Blank()
          Text(`${Math.round((this.frame.vehicle.flight.headingDeg + 10) % 360)}`).fontSize(11).fontColor('#528096')
          Blank()
          Text(`${Math.round((this.frame.vehicle.flight.headingDeg + 20) % 360)}`).fontSize(11).fontColor('#3C6478')
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 4, bottom: 4 })
        .backgroundColor('#02070C')
        .border({ width: 1, color: '#143044' })

        // Hero Speed Arc + compact 3x2 auxiliary readout grid
        Row({ space: 8 }) {
          Column() {
            SpeedArcGauge({
              speedMps: this.frame.vehicle.flight.speedMps,
              scmMps: this.frame.vehicle.flight.scmMps,
              isNav: this.frame.vehicle.masterMode === 'NAV',
              isQt: this.frame.vehicle.quantum.state === 'TRAVELING',
              gaugeSize: this.isLandscape ? 176 : 140
            })
          }
          .layoutWeight(1.18)
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)

          Column({ space: 4 }) {
            Row({ space: 4 }) {
              Column({ space: 1 }) {
                Text('ALT 海高').fontSize(9).fontColor('#5B8FA6')
                Text(`${Math.round(this.frame.vehicle.flight.altitudeM)}m`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
              }
              .layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start).padding({ left: 6, right: 4, top: 4, bottom: 4 })
              .backgroundColor('#03080D').border({ width: { left: 2, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })

              Column({ space: 1 }) {
                Text('RAD 雷高').fontSize(9).fontColor('#5B8FA6')
                Text(`${Math.round(this.frame.vehicle.flight.radarAltitudeM)}m`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
              }
              .layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start).padding({ left: 6, right: 4, top: 4, bottom: 4 })
              .backgroundColor('#03080D').border({ width: { left: 2, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
            }
            .width('100%')

            Row({ space: 4 }) {
              Column({ space: 1 }) {
                Text('VSI 升降').fontSize(9).fontColor('#5B8FA6')
                Text(`${this.frame.vehicle.flight.vsiMps >= 0 ? '+' : ''}${this.frame.vehicle.flight.vsiMps.toFixed(1)}`)
                  .fontSize(13).fontWeight(FontWeight.Bold).fontColor('#5CD9A2')
              }
              .layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start).padding({ left: 6, right: 4, top: 4, bottom: 4 })
              .backgroundColor('#03080D').border({ width: { left: 2, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })

              Column({ space: 1 }) {
                Text('G / PEAK').fontSize(9).fontColor('#5B8FA6')
                Text(`${this.frame.vehicle.flight.gCurrent.toFixed(1)}/${this.frame.vehicle.flight.gPeak.toFixed(1)}`)
                  .fontSize(13).fontWeight(FontWeight.Bold).fontColor('#F0AD4E')
              }
              .layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start).padding({ left: 6, right: 4, top: 4, bottom: 4 })
              .backgroundColor('#03080D').border({ width: { left: 2, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
            }
            .width('100%')

            Row({ space: 4 }) {
              Column({ space: 1 }) {
                Text('ATM 大气').fontSize(9).fontColor('#5B8FA6')
                Text(`${this.frame.vehicle.flight.atmosphericDensity.toFixed(2)}`)
                  .fontSize(13).fontWeight(FontWeight.Bold).fontColor('#BEEBF5')
              }
              .layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start).padding({ left: 6, right: 4, top: 4, bottom: 4 })
              .backgroundColor('#03080D').border({ width: { left: 2, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })

              Column({ space: 1 }) {
                Text('ROLE 岗位').fontSize(9).fontColor('#5B8FA6')
                Text(this.frame.actor.crewRole)
                  .fontSize(12).fontWeight(FontWeight.Bold).fontColor('#2DC4E4')
              }
              .layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start).padding({ left: 6, right: 4, top: 4, bottom: 4 })
              .backgroundColor('#03080D').border({ width: { left: 2, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
            }
            .width('100%')
          }
          .layoutWeight(0.82)
          .justifyContent(FlexAlign.Center)
        }
        .layoutWeight(1)
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // Compact segmented HYD / QTF / BST bars
        Row({ space: 5 }) {
          Column({ space: 3 }) {
            Row() {
              Text('HYD').fontSize(9.5).fontColor('#6CA4BA')
              Blank()
              Text(`${Math.round(this.frame.vehicle.flight.hydrogenPct)}%`).fontSize(11).fontWeight(FontWeight.Bold).fontColor('#BEEBF5')
            }.width('100%')
            SegmentedHudBar({ percent: this.frame.vehicle.flight.hydrogenPct, segments: 10, barColor: '#2DC4E4', barHeight: 6 })
          }
          .layoutWeight(1).padding(5).backgroundColor('#03080D').border({ width: 1, color: '#143044' })

          Column({ space: 3 }) {
            Row() {
              Text('QTF').fontSize(9.5).fontColor('#6CA4BA')
              Blank()
              Text(`${Math.round(this.frame.vehicle.flight.quantumPct)}%`).fontSize(11).fontWeight(FontWeight.Bold).fontColor('#BEEBF5')
            }.width('100%')
            SegmentedHudBar({ percent: this.frame.vehicle.flight.quantumPct, segments: 10, barColor: '#38AEE8', barHeight: 6 })
          }
          .layoutWeight(1).padding(5).backgroundColor('#03080D').border({ width: 1, color: '#143044' })

          Column({ space: 3 }) {
            Row() {
              Text('BST').fontSize(9.5).fontColor('#A87A2A')
              Blank()
              Text(`${Math.round(this.frame.vehicle.flight.boostReservesPct)}%`).fontSize(11).fontWeight(FontWeight.Bold).fontColor('#F0AD4E')
            }.width('100%')
            SegmentedHudBar({ percent: this.frame.vehicle.flight.boostReservesPct, segments: 10, barColor: '#E89A2C', barHeight: 6 })
          }
          .layoutWeight(1).padding(5).backgroundColor('#03080D').border({ width: 1, color: '#143044' })
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .padding(10)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  @Builder
  QuantumStatePill(label: string, active: boolean, accent: string) {
    Text(label)
      .layoutWeight(1)
      .fontSize(9.5)
      .fontWeight(FontWeight.Bold)
      .textAlign(TextAlign.Center)
      .padding({ top: 4, bottom: 4 })
      .fontColor(active ? '#000000' : '#4B6F82')
      .backgroundColor(active ? accent : '#040B12')
      .border({ width: 1, color: active ? accent : '#163245' })
  }

  @Builder
  QuantumCard() {
    Column() {
      this.PanelHeader(
        'QDRV / 量子跃迁',
        this.frame.vehicle.quantum.state,
        this.frame.vehicle.quantum.state === 'TRAVELING' ? '#2DC4E4' : (this.frame.vehicle.quantum.state === 'ALIGNING' ? '#E89A2C' : '#528096')
      )
      Column({ space: 5 }) {
        // 5-stage quantum state strip
        Row({ space: 3 }) {
          this.QuantumStatePill('OFF', this.frame.vehicle.quantum.state === 'OFF', '#64748B')
          this.QuantumStatePill('IDLE', this.frame.vehicle.quantum.state === 'IDLE', '#33C784')
          this.QuantumStatePill('ALIGN', this.frame.vehicle.quantum.state === 'ALIGNING', '#E89A2C')
          this.QuantumStatePill('JUMP', this.frame.vehicle.quantum.state === 'TRAVELING', '#2DC4E4')
          this.QuantumStatePill('COOL', this.frame.vehicle.quantum.state === 'COOLDOWN', '#E89A2C')
        }.width('100%')

        Row() {
          Column({ space: 1 }) {
            Text('NAV TARGET').fontSize(9).fontColor('#5B8FA6')
            Text(this.frame.vehicle.quantum.destination.length > 0 ? this.frame.vehicle.quantum.destination : 'NO LOCK')
              .fontSize(15).fontWeight(FontWeight.Bold).fontColor('#D8F5FC').maxLines(1)
          }.alignItems(HorizontalAlign.Start)
          Blank()
          Column({ space: 1 }) {
            Text(this.frame.vehicle.quantum.state === 'TRAVELING' ? 'ETA' : 'DIST').fontSize(9).fontColor('#5B8FA6')
            Text(this.frame.vehicle.quantum.state === 'TRAVELING'
              ? `${Math.round(this.frame.vehicle.quantum.etaSec)}s`
              : `${(this.frame.vehicle.quantum.remainingDistanceM / 1000000000).toFixed(1)}M km`)
              .fontSize(15).fontWeight(FontWeight.Bold)
              .fontColor(this.frame.vehicle.quantum.state === 'TRAVELING' ? '#2DC4E4' : '#BEEBF5')
          }.alignItems(HorizontalAlign.End)
        }.width('100%')

        Blank()

        Row({ space: 6 }) {
          Text('SPOOL').width(42).fontSize(9.5).fontColor('#6CA4BA')
          SegmentedHudBar({ percent: this.frame.vehicle.quantum.spoolPct, segments: 14, barColor: '#2DC4E4', barHeight: 7 })
            .layoutWeight(1)
          Text(`${Math.round(this.frame.vehicle.quantum.spoolPct)}%`).width(32).fontSize(10).fontWeight(FontWeight.Bold).textAlign(TextAlign.End).fontColor('#BEEBF5')
        }.width('100%')

        Row({ space: 6 }) {
          Text('CALIB').width(42).fontSize(9.5).fontColor('#A87A2A')
          SegmentedHudBar({ percent: this.frame.vehicle.quantum.calibrationPct, segments: 14, barColor: '#E89A2C', barHeight: 7 })
            .layoutWeight(1)
          Text(`${Math.round(this.frame.vehicle.quantum.calibrationPct)}%`).width(32).fontSize(10).fontWeight(FontWeight.Bold).textAlign(TextAlign.End).fontColor('#F0AD4E')
        }.width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .padding(8)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  @Builder
  DefenseCard() {
    Column() {
      this.PanelHeader(
        'DEFENSE / 护盾与武器',
        `HULL ${Math.round(this.frame.vehicle.healthPct)}% · ${this.frame.vehicle.shields.facesPct.length}F`
      )
      Row({ space: 8 }) {
        // Hero Shield Wireframe Diagram
        Column() {
          ShieldWireframeGauge({
            facesPct: this.frame.vehicle.shields.facesPct,
            hitFlash: this.frame.annunciators.hit === 'MAJOR_FLASHING',
            gaugeSize: this.isLandscape ? 156 : 122
          })
        }
        .layoutWeight(1.15)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        // Compact auxiliary defense/weapon/contract column
        Column({ space: 5 }) {
          Row() {
            Text(`SHLD ${Math.round(this.frame.vehicle.shields.levelPct)}%`)
              .fontSize(14).fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
            Blank()
            Text(this.frame.weapons.gimbalsLocked ? 'GIMB' : 'FREE')
              .fontSize(9).fontWeight(FontWeight.Bold).fontColor('#F0AD4E')
              .padding({ left: 5, right: 5, top: 2, bottom: 2 }).backgroundColor('#241705').border({ width: 1, color: '#8A5B14' })
          }
          .width('100%')

          Row() {
            Text(this.frame.weapons.presetName).fontSize(10).fontWeight(FontWeight.Bold).fontColor('#89C2D4')
            Blank()
            Text(`${this.frame.weapons.readyCount}/${this.frame.weapons.totalCount} RDY`).fontSize(10).fontWeight(FontWeight.Bold).fontColor('#5CD9A2')
          }
          .width('100%')
          .padding({ bottom: 3 })
          .border({ width: { bottom: 1 }, color: '#18364A' })

          Row({ space: 5 }) {
            Row() {
              Text('DCY').fontSize(9.5).fontColor('#A87A2A')
              Blank()
              Text(`${this.frame.weapons.decoyCount}`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
            }
            .layoutWeight(1).padding({ left: 6, right: 6, top: 4, bottom: 4 })
            .backgroundColor('#03080D').border({ width: 1, color: '#143044' })

            Row() {
              Text('NSE').fontSize(9.5).fontColor('#5B8FA6')
              Blank()
              Text(`${this.frame.weapons.noiseCount}`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
            }
            .layoutWeight(1).padding({ left: 6, right: 6, top: 4, bottom: 4 })
            .backgroundColor('#03080D').border({ width: 1, color: '#143044' })
          }.width('100%')

          Column({ space: 2 }) {
            Row() {
              Text(`OBJ ${this.frame.actor.contractCompleted}/${this.frame.actor.contractTotal}`)
                .fontSize(9.5).fontColor('#7DB6CB').layoutWeight(1).maxLines(1)
              Text(`T-${Math.round(this.frame.actor.contractEtaSec / 60)}m`).fontSize(9.5).fontColor('#E89A2C')
            }.width('100%')
            SegmentedHudBar({
              percent: this.frame.actor.contractTotal > 0 ? (this.frame.actor.contractCompleted / this.frame.actor.contractTotal) * 100 : 0,
              segments: 10, barColor: '#E89A2C', barHeight: 4
            })
          }.width('100%')
        }
        .layoutWeight(0.85)
        .justifyContent(FlexAlign.Center)
      }
      .layoutWeight(1)
      .width('100%')
      .padding(10)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  @Builder
  TactileBtn(en: string, sub: string, active: boolean, accent: string, actionId: string) {
    Column({ space: 2 }) {
      Text(en).fontSize(this.isLandscape ? 13 : 11.5).fontWeight(FontWeight.Bold).letterSpacing(1.0)
        .fontColor(active ? '#DCF7FD' : '#7FA7B8')
      if (sub.length > 0) {
        Text(sub).fontSize(10).fontColor(active ? accent : '#4A6E82')
      }
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(active ? '#0E2A3A' : '#08121B')
    .border({
      width: { top: active ? 2.5 : 1, left: 1, right: 1, bottom: 1 },
      color: active ? accent : '#1A3B4E'
    })
    .onClick(() => {
      this.handleAction(actionId);
    })
  }

  @Builder
  ControlsCard() {
    Column() {
      this.PanelHeader('CONTROLS / 飞控', 'ACTION')
      Column({ space: 6 }) {
        // Primary controls + tall double-height PING single-tap button
        Row({ space: 6 }) {
          Column({ space: 6 }) {
            Row({ space: 6 }) {
              this.TactileBtn('GEAR', this.frame.vehicle.gearState === 'RETRACTED' ? 'UP' : (this.frame.vehicle.gearState === 'DEPLOYED' ? 'DOWN' : this.frame.vehicle.gearState), this.frame.vehicle.gearState !== 'RETRACTED', '#33C784', 'toggle_gear')
              this.TactileBtn('VTOL', this.frame.vehicle.vtolState === 'DEPLOYED' ? 'ON' : 'OFF', this.frame.vehicle.vtolState === 'DEPLOYED', '#2DC4E4', 'toggle_vtol')
            }.layoutWeight(1).width('100%')

            Row({ space: 6 }) {
              this.TactileBtn('LIGHTS', this.frame.vehicle.lightsOn ? 'ON' : 'OFF', this.frame.vehicle.lightsOn, '#2DC4E4', 'toggle_lights')
              this.TactileBtn('NV', this.frame.vehicle.ifcs.nightVision ? 'ON' : 'OFF', this.frame.vehicle.ifcs.nightVision, '#33C784', 'toggle_nv')
            }.layoutWeight(1).width('100%')
          }.layoutWeight(2).height('100%')

          // Large dedicated single-tap PING button
          Column({ space: 4 }) {
            Text('◎').fontSize(26).fontColor('#2DC4E4')
            Text('PING').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#DCF7FD').letterSpacing(2.4)
          }
          .layoutWeight(1)
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#0D2E40')
          .border({ width: { top: 2.5, left: 1.5, right: 1.5, bottom: 1.5 }, color: '#2DC4E4' })
          .onClick(() => {
            this.handleAction('v_invoke_ping', 0);
          })
        }
        .layoutWeight(2)
        .width('100%')

        Row({ space: 6 }) {
          this.TactileBtn('DOORS', this.frame.vehicle.doorsOpen ? 'OPEN' : 'SHUT', this.frame.vehicle.doorsOpen, '#E89A2C', 'toggle_doors')
          this.TactileBtn('LOCK', this.frame.vehicle.doorsLocked ? 'LCKD' : 'FREE', this.frame.vehicle.doorsLocked, '#2DC4E4', 'toggle_lock')
          this.TactileBtn('MODE', this.frame.vehicle.masterMode, true, this.masterModeColor(), 'cycle_master_mode')
        }
        .layoutWeight(1)
        .width('100%')

        // IFCS toggles: single-line concise labels in portrait so zero squeezing
        Row({ space: 5 }) {
          this.TactileBtn('CPL', this.isLandscape ? '耦合' : '', this.frame.vehicle.ifcs.coupled, '#2DC4E4', 'toggle_coupled')
          this.TactileBtn('ESP', this.isLandscape ? '精度' : '', this.frame.vehicle.ifcs.esp, '#2DC4E4', 'toggle_esp')
          this.TactileBtn('G-SAFE', this.isLandscape ? '保护' : '', this.frame.vehicle.ifcs.gSafe, '#2DC4E4', 'toggle_g_safe')
        }
        .layoutWeight(0.85)
        .width('100%')

        Row({ space: 5 }) {
          this.TactileBtn('CRUISE', this.isLandscape ? '巡航' : '', this.frame.vehicle.ifcs.cruise, '#2DC4E4', 'toggle_cruise')
          this.TactileBtn('LIM', this.isLandscape ? '限速' : '', this.frame.vehicle.ifcs.speedLimiter, '#2DC4E4', 'toggle_speed_limiter')
          this.TactileBtn('PROX', this.isLandscape ? '防撞' : '', this.frame.vehicle.ifcs.proximityAssist, '#2DC4E4', 'toggle_proximity')
        }
        .layoutWeight(0.85)
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .padding(8)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  @Builder
  BreakerBtn(key: string, en: string, zh: string) {
    Column({ space: 4 }) {
      Text(en).fontSize(15).fontWeight(FontWeight.Bold).letterSpacing(1.1)
        .fontColor(this.getPowerBool(key) ? '#DCF7FD' : '#4C6878')
      Text(`${zh} · ${this.getPowerBool(key) ? 'ON' : 'OFF'}`)
        .fontSize(11).fontColor(this.getPowerBool(key) ? '#2DC4E4' : '#3A5362')
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.getPowerBool(key) ? '#0D2B3B' : '#070E16')
    .border({
      width: { top: this.getPowerBool(key) ? 2.5 : 1, left: 1, right: 1, bottom: 1 },
      color: this.getPowerBool(key) ? '#2DC4E4' : '#183344'
    })
    .onClick(() => {
      this.handleTogglePowerBool(key);
    })
  }

  @Builder
  PowerPage() {
    Row({ space: 8 }) {
      Column() {
        PowerPipsPanel({
          pools: this.frame.powerGrid.pool,
          totalBudget: this.frame.powerGrid.totalBudget,
          usedBudget: this.frame.powerGrid.usedBudget,
          canControl: this.powerGridControl || this.showDebug,
          largeMode: true,
          onAdjustPip: (poolId: string, delta: number) => {
            this.handleAdjustPip(poolId, delta);
          }
        })
      }.layoutWeight(7).height('100%')

      Column() {
        this.PanelHeader('BREAKERS / 9路总开关', 'V1 BOOL')
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            this.BreakerBtn('powerplants', 'PWR PLT', '发电')
            this.BreakerBtn('engines', 'ENG', '引擎')
            this.BreakerBtn('weapons', 'WPN', '武器')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            this.BreakerBtn('coolers', 'COOL', '冷却')
            this.BreakerBtn('lifeSupport', 'LIFE', '维生')
            this.BreakerBtn('gravityGenerators', 'GRAV', '重力')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            this.BreakerBtn('sensors', 'RADR', '雷达')
            this.BreakerBtn('shieldGenerators', 'SHLD G', '盾源')
            this.BreakerBtn('shieldEmitters', 'SHLD E', '盾发')
          }.layoutWeight(1).width('100%')
        }
        .layoutWeight(1).width('100%').padding(8)
      }
      .layoutWeight(5).height('100%')
      .backgroundColor('#060D15')
      .border({ width: 1, color: '#1B4358' })
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  VitalCell(label: string, val: string, pct: number, col: string) {
    Column({ space: 8 }) {
      Text(label).fontSize(11).fontColor('#6CA4BA').letterSpacing(0.6)
      Text(val).fontSize(26).fontWeight(FontWeight.Bold).fontColor(col)
      if (pct >= 0) {
        SegmentedHudBar({ percent: pct, segments: 12, barColor: col, barHeight: 7 })
      }
    }
    .layoutWeight(1)
    .height('100%')
    .padding(14)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#03080D')
    .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
  }

  @Builder
  FootPage() {
    Row({ space: 8 }) {
      Column() {
        this.PanelHeader('BIO-VITALS / 体征', 'ACTOR')
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            this.VitalCell('HEALTH 生命', `${Math.round(this.frame.actor.healthPct)}%`, this.frame.actor.healthPct, '#33C784')
            this.VitalCell('OXYGEN 氧气', `${Math.round(this.frame.actor.oxygenPct)}%`, this.frame.actor.oxygenPct, '#2DC4E4')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            this.VitalCell('HUNGER 饥饿', `${Math.round(this.frame.actor.hungerPct)}%`, this.frame.actor.hungerPct, '#38AEE8')
            this.VitalCell('THIRST 口渴', `${Math.round(this.frame.actor.thirstPct)}%`, this.frame.actor.thirstPct, '#E89A2C')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            this.VitalCell('TEMP 体温', `${this.frame.actor.bodyTempC.toFixed(1)}°C`, -1, '#D8F5FC')
            this.VitalCell('HEART 心率', `${Math.round(this.frame.actor.heartRateBpm)} BPM`, -1, '#D8F5FC')
          }.layoutWeight(1).width('100%')
        }.layoutWeight(1).width('100%').padding(8)
      }.layoutWeight(1).height('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })

      Column() {
        this.PanelHeader('ENVIRONMENT / 环境', 'LOCAL')
        Column({ space: 6 }) {
          Column({ space: 3 }) {
            Text('LOCATION HIERARCHY').fontSize(10).fontColor('#5B8FA6')
            Text(this.frame.actor.locationPath).fontSize(15).fontWeight(FontWeight.Bold).fontColor('#D8F5FC').maxLines(1)
            Text(`管辖：${this.frame.actor.jurisdiction}`).fontSize(11).fontColor('#7CAFC4').maxLines(1)
          }.width('100%').padding(12).alignItems(HorizontalAlign.Start).backgroundColor('#03080D').border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
          Row({ space: 6 }) {
            this.VitalCell('EXT TEMP', `${Math.round(this.frame.actor.externalTempC)}°C`, -1, '#E89A2C')
            this.VitalCell('GRAVITY', `${this.frame.actor.gravityG.toFixed(2)} G`, -1, '#D8F5FC')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            this.VitalCell('RADIATION', `${this.frame.actor.radiationRate.toFixed(2)}`, -1, '#33C784')
            this.VitalCell('PRESSURE', `${this.frame.actor.pressureAtm.toFixed(1)} atm`, -1, '#D8F5FC')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            this.VitalCell('CRIMESTAT', `CS ${this.frame.actor.crimeStat}`, -1, this.frame.actor.crimeStat > 0 ? '#DF3E47' : '#33C784')
            this.VitalCell('INTOX 中毒', this.frame.actor.intoxLevel === 0 ? 'SOBER' : `LV ${this.frame.actor.intoxLevel}`, -1, this.frame.actor.intoxLevel === 0 ? '#5CD9A2' : '#E89A2C')
          }.layoutWeight(1).width('100%')
        }.layoutWeight(1).width('100%').padding(10)
      }.layoutWeight(1).height('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })

      Column() {
        this.PanelHeader('CONTRACT / 资产任务', 'UEC')
        Column({ space: 8 }) {
          Column({ space: 4 }) {
            Text('BALANCE (UEC)').fontSize(10.5).fontColor('#5B8FA6')
            Text(`${this.frame.actor.uecBalance}`).fontSize(30).fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
          }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor('#03080D').border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })

          Column({ space: 8 }) {
            Row() {
              Text('TRACKED CONTRACT').fontSize(11).fontWeight(FontWeight.Bold).fontColor('#E89A2C')
              Blank()
              Text(`T-${Math.round(this.frame.actor.contractEtaSec / 60)}m`).fontSize(12).fontWeight(FontWeight.Bold).fontColor('#E89A2C')
            }.width('100%')
            Text(this.frame.actor.contractTitle).fontSize(17).fontWeight(FontWeight.Bold).fontColor('#D8F5FC').maxLines(1)
            Text(this.frame.actor.contractObjective).fontSize(13).fontColor('#8CC0D4')
            SegmentedHudBar({
              percent: this.frame.actor.contractTotal > 0 ? (this.frame.actor.contractCompleted / this.frame.actor.contractTotal) * 100 : 0,
              segments: 14,
              barColor: '#E89A2C',
              barHeight: 9
            })
            Text(`PROGRESS · ${this.frame.actor.contractCompleted}/${this.frame.actor.contractTotal} OBJECTIVES`)
              .fontSize(10.5).fontColor('#6CA4BA')
          }
          .layoutWeight(1).width('100%').padding(14).justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Start).backgroundColor('#03080D').border({ width: 1, color: '#143044' })

          Button('◎  PING')
            .width('100%').height(52).fontSize(15).fontWeight(FontWeight.Bold).letterSpacing(2.5)
            .fontColor('#DCF7FD').backgroundColor('#0D2E40').borderRadius(0).border({ width: { top: 2.5, left: 1.5, right: 1.5, bottom: 1.5 }, color: '#2DC4E4' })
            .onClick(() => this.handleAction('v_invoke_ping', 0))
        }.layoutWeight(1).width('100%').padding(10)
      }.layoutWeight(1).height('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  BottomNavBar() {
    Row({ space: 6 }) {
      Button('// MFD 主控')
        .layoutWeight(1).height(48).fontSize(14).fontWeight(FontWeight.Bold).letterSpacing(1.4).borderRadius(0)
        .fontColor(this.activePage === 'mfd' ? '#E2F8FD' : '#779BAE')
        .backgroundColor(this.activePage === 'mfd' ? '#103447' : '#060D15')
        .border({ width: { top: this.activePage === 'mfd' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'mfd' ? '#2DC4E4' : '#1A3B4E' })
        .onClick(() => { this.activePage = 'mfd'; })

      Button('// 电力 & 9路')
        .layoutWeight(1).height(48).fontSize(14).fontWeight(FontWeight.Bold).letterSpacing(1.4).borderRadius(0)
        .fontColor(this.activePage === 'power' ? '#E2F8FD' : '#779BAE')
        .backgroundColor(this.activePage === 'power' ? '#103447' : '#060D15')
        .border({ width: { top: this.activePage === 'power' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'power' ? '#2DC4E4' : '#1A3B4E' })
        .onClick(() => { this.activePage = 'power'; })

      Button('// ON-FOOT')
        .layoutWeight(1).height(48).fontSize(14).fontWeight(FontWeight.Bold).letterSpacing(1.4).borderRadius(0)
        .fontColor(this.activePage === 'foot' ? '#E2F8FD' : '#779BAE')
        .backgroundColor(this.activePage === 'foot' ? '#103447' : '#060D15')
        .border({ width: { top: this.activePage === 'foot' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'foot' ? '#2DC4E4' : '#1A3B4E' })
        .onClick(() => { this.activePage = 'foot'; })
    }
    .width('100%')
  }

  build() {
    Column({ space: 6 }) {
      this.TopHeader()

      if (this.activePage === 'power') {
        this.PowerPage()
      } else if (this.activePage === 'foot') {
        this.FootPage()
      } else if (this.isLandscape) {
        // 3420x2160 & 2160x1574: 3-column battle deck, hero speed & shield prioritized
        Row({ space: 6 }) {
          Column({ space: 6 }) {
            Column() { this.FlightCard() }.layoutWeight(1.36).width('100%')
            Column() { this.QuantumCard() }.layoutWeight(0.64).width('100%')
          }.layoutWeight(1.06).height('100%')

          Column({ space: 6 }) {
            Column() { this.DefenseCard() }.layoutWeight(1.00).width('100%')
            Column() {
              PowerPipsPanel({
                pools: this.frame.powerGrid.pool,
                totalBudget: this.frame.powerGrid.totalBudget,
                usedBudget: this.frame.powerGrid.usedBudget,
                canControl: this.powerGridControl || this.showDebug,
                largeMode: false,
                onAdjustPip: (poolId: string, delta: number) => {
                  this.handleAdjustPip(poolId, delta);
                }
              })
            }.layoutWeight(1.00).width('100%')
          }.layoutWeight(1.02).height('100%')

          Column() { this.ControlsCard() }.layoutWeight(0.92).height('100%')
        }
        .layoutWeight(1)
        .width('100%')
      } else {
        // 2160x3420 portrait: 4-tier vertical stack, hero speed & shield emphasized
        Column({ space: 6 }) {
          Column() { this.FlightCard() }.layoutWeight(1.18).width('100%')
          Row({ space: 6 }) {
            Column() { this.QuantumCard() }.layoutWeight(0.88).height('100%')
            Column() { this.DefenseCard() }.layoutWeight(1.12).height('100%')
          }.layoutWeight(0.82).width('100%')
          Column() {
            PowerPipsPanel({
              pools: this.frame.powerGrid.pool,
              totalBudget: this.frame.powerGrid.totalBudget,
              usedBudget: this.frame.powerGrid.usedBudget,
              canControl: this.powerGridControl || this.showDebug,
              largeMode: false,
              onAdjustPip: (poolId: string, delta: number) => {
                this.handleAdjustPip(poolId, delta);
              }
            })
          }.layoutWeight(0.88).width('100%')
          Column() { this.ControlsCard() }.layoutWeight(1.12).width('100%')
        }
        .layoutWeight(1)
        .width('100%')
      }

      this.BottomNavBar()
    }
    .width('100%')
    .height('100%')
    .padding(8)
    .backgroundColor('#03060A')
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w: number = Number(newVal.width);
      const h: number = Number(newVal.height);
      this.isLandscape = w >= h;
    })
  }
}
