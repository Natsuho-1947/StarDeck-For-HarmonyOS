import { preferences } from '@kit.ArkData';
import { common, Want } from '@kit.AbilityKit';
import {
  ActionResultMessage,
  createDefaultFrame,
  HelloMessage,
  PipPoolItem,
  PowerBoolState,
  TelemetryFrame,
  WeaponUnitItem
} from '../models/TelemetryModels';
import { TelemetryClient } from '../services/TelemetryClient';
import { PowerPipsPanel } from '../components/PowerPipsPanel';
import { CompassTapeGauge, SegmentedHudBar, ShieldWireframeGauge, SpeedArcGauge } from '../components/CockpitGauges';
import { CockpitButton } from '../components/CockpitButton';
import { AnnunciatorLamp, QuantumStatePillView, ReadOnlyBreakerView, VitalMetricTile } from '../components/HudWidgets';
import { OperatorModeDial, SpeedLimiterWheel } from '../components/CockpitControls';
import { PrivacyModalView } from '../components/PrivacyDialog';
import { triggerHapticTick } from '../utils/Haptics';

@Entry
@Component
struct Index {
  @State bridgeUrl: string = 'ws://127.0.0.1:29430/ws';
  @State showSettings: boolean = false;
  @State showDebug: boolean = false;
  @State connStatus: string = 'DISCONNECTED';
  @State sourceName: string = 'offline';
  @State powerGridControl: boolean = true;
  @State activePage: string = 'mfd'; // 'mfd' | 'weapons' | 'power' | 'work' | 'foot'
  @State workSubTab: string = 'auto'; // 'auto' | 'mining' | 'salvage'
  @State isLandscape: boolean = true;
  @State lastFeedback: string = '';
  @State frame: TelemetryFrame = createDefaultFrame();
  @State flashPhase: boolean = false;
  @State showPrivacyModal: boolean = false;
  @State privacyIsFirstLaunch: boolean = false;
  @State privacyAccepted: boolean = false;
  @State speedBigOnly: boolean = false;
  @State isSmallWindow: boolean = false;
  @State private shiftX: number = 0;
  @State private shiftY: number = 0;
  @StorageProp('safeTopVp') safeTopVp: number = 0;
  @StorageProp('safeBottomVp') safeBottomVp: number = 0;
  @StorageProp('titleBtnRightVp') titleBtnRightVp: number = 0;
  @StorageProp('titleBtnBottomVp') titleBtnBottomVp: number = 0;

  private client: TelemetryClient | null = null;
  private speedModeManuallySet: boolean = false;
  private flashTimer: number = -1;
  private shiftTimer: number = -1;
  private shiftStep: number = 0;
  private readonly shiftPatternX: number[] = [0, 2, 3, 2, 0, -2, -3, -2, 0];
  private readonly shiftPatternY: number[] = [0, 0, 2, 3, 2, 3, 2, 0, -2];
  private gearTimer: number = -1;
  private lastLocomotion: string = 'SEATED';
  private lastOpMode: string = 'FLIGHT';
  private pendingPowerVal: Record<string, boolean> = {};
  private pendingPowerUntil: Record<string, number> = {};

  aboutToAppear(): void {
    this.loadSavedBridgeUrl();
    this.flashTimer = setInterval(() => {
      this.flashPhase = !this.flashPhase;
    }, 520);
    // Subtle OLED burn-in protection: orbit root layout ±3vp every 45s (seamless inside 8vp #03060A margin)
    this.shiftTimer = setInterval(() => {
      this.shiftStep = (this.shiftStep + 1) % this.shiftPatternX.length;
      this.shiftX = this.shiftPatternX[this.shiftStep];
      this.shiftY = this.shiftPatternY[this.shiftStep];
    }, 45000);

    this.client = new TelemetryClient({
      onStatusChange: (status: string, detail: string) => {
        this.connStatus = status;
        if (status === 'CONNECTED') {
          this.lastFeedback = `LINK OK ${detail}`;
          this.saveBridgeUrl(detail);
          this.dismissInputFocus();
          this.showSettings = false;
        } else if (status === 'CONNECTING') {
          this.lastFeedback = `CONNECTING ${detail}`;
        } else if (status === 'ERROR') {
          this.lastFeedback = `LINK ERR ${detail}`;
        } else if (status === 'DISCONNECTED') {
          this.sourceName = 'offline';
          this.powerGridControl = true;
          this.lastFeedback = detail === 'closed' ? 'LINK CLOSED' : '';
        }
      },
      onHello: (hello: HelloMessage) => {
        this.sourceName = hello.source;
        this.powerGridControl = hello.capabilities.powerGridControl;
        this.lastFeedback = `${hello.source.toUpperCase()} v${hello.protocolVersion} · ${hello.streamHz}Hz`;
      },
      onTelemetry: (nextFrame: TelemetryFrame) => {
        this.frame = this.applyPendingPowerOverrides(nextFrame);
        // Auto-switch between Ship MFD, Work Mode (Mining/Salvage), and ON-FOOT
        const loc: string = nextFrame.actor.locomotion;
        const op: string = nextFrame.actor.operatorMode;
        if (loc !== this.lastLocomotion) {
          this.lastLocomotion = loc;
          if (loc === 'ON_FOOT' || loc === 'EVA') {
            this.activePage = 'foot';
          } else if (loc === 'SEATED' && this.activePage === 'foot') {
            this.activePage = (op === 'MINING' || op === 'SALVAGE') ? 'work' : 'mfd';
          }
        }
        if (op !== this.lastOpMode) {
          this.lastOpMode = op;
          if (loc === 'SEATED') {
            if (op === 'MINING') {
              this.workSubTab = 'mining';
              this.activePage = 'work';
            } else if (op === 'SALVAGE') {
              this.workSubTab = 'salvage';
              this.activePage = 'work';
            } else if (this.activePage === 'work' && (op === 'FLIGHT' || op === 'COMBAT' || op === 'QT_NAV')) {
              this.activePage = 'mfd';
            }
          }
        }
      },
      onActionResult: (result: ActionResultMessage) => {
        if (!result.ok) {
          this.lastFeedback = `${result.actionId}: ${result.message}`;
          if (result.actionId === 'powerplants' || result.actionId === 'engines' || result.actionId === 'weapons' || result.actionId === 'shields') {
            this.pendingPowerUntil[result.actionId] = 0;
          }
        }
      }
    });
  }

  aboutToDisappear(): void {
    if (this.flashTimer !== -1) {
      clearInterval(this.flashTimer);
      this.flashTimer = -1;
    }
    if (this.shiftTimer !== -1) {
      clearInterval(this.shiftTimer);
      this.shiftTimer = -1;
    }
    if (this.gearTimer !== -1) {
      clearTimeout(this.gearTimer);
      this.gearTimer = -1;
    }
    if (this.client) {
      this.client.disconnect();
    }
  }

  private readonly bridgeReleaseUrl: string =
    'https://github.com/Natsuho-1947/StarDeck-For-HarmonyOS/releases/latest';

  private openBridgeDownload(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: this.bridgeReleaseUrl
      };
      ctx.startAbility(want).then(() => {
        this.lastFeedback = '已在浏览器打开 PC 桥接端下载页';
      }).catch(() => {
        this.lastFeedback = '请长按复制 PC 桥接端下载链接访问';
      });
    } catch (_err) {
      this.lastFeedback = '请长按复制 PC 桥接端下载链接访问';
    }
  }

  private getPrefs(): preferences.Preferences | null {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (!ctx) {
        return null;
      }
      return preferences.getPreferencesSync(ctx, { name: 'citizenmfd_prefs' });
    } catch (_err) {
      return null;
    }
  }

  private loadSavedBridgeUrl(): void {
    const prefs: preferences.Preferences | null = this.getPrefs();
    if (!prefs) {
      this.privacyAccepted = false;
      this.privacyIsFirstLaunch = true;
      this.showPrivacyModal = true;
      return;
    }
    try {
      const saved: preferences.ValueType = prefs.getSync('bridge_url', '');
      if (typeof saved === 'string' && saved.trim().length > 0) {
        this.bridgeUrl = saved.trim();
      }
      const accepted: preferences.ValueType = prefs.getSync('privacy_accepted', false);
      if (accepted === true) {
        this.privacyAccepted = true;
        this.showPrivacyModal = false;
      } else {
        this.privacyAccepted = false;
        this.privacyIsFirstLaunch = true;
        this.showPrivacyModal = true;
      }
    } catch (_err) {
      this.privacyAccepted = false;
      this.privacyIsFirstLaunch = true;
      this.showPrivacyModal = true;
    }
  }

  private acceptPrivacyPolicy(): void {
    this.privacyAccepted = true;
    this.privacyIsFirstLaunch = false;
    this.showPrivacyModal = false;
    const prefs: preferences.Preferences | null = this.getPrefs();
    if (prefs) {
      try {
        prefs.putSync('privacy_accepted', true);
        prefs.flush().catch(() => {});
      } catch (_err) {
        // Ignore storage write failure
      }
    }
  }

  private declinePrivacyAndExit(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (ctx) {
        ctx.terminateSelf().catch(() => {});
      }
    } catch (_err) {
      // Ignore if running in previewer
    }
  }

  private saveBridgeUrl(url: string): void {
    const clean: string = url.trim();
    if (clean.length === 0) {
      return;
    }
    const prefs: preferences.Preferences | null = this.getPrefs();
    if (!prefs) {
      return;
    }
    try {
      prefs.putSync('bridge_url', clean);
      prefs.flush().catch(() => {});
    } catch (_err) {
      // Ignore storage write failure
    }
  }

  private dismissInputFocus(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (_err) {
      // Ignore if UI context is not ready yet
    }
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
      if (this.gearTimer !== -1) {
        clearTimeout(this.gearTimer);
        this.gearTimer = -1;
      }
      const deploying: boolean = v.gearState === 'RETRACTED' || v.gearState === 'RETRACTING';
      nextGear = deploying ? 'DEPLOYING' : 'RETRACTING';
      const finalGear: string = deploying ? 'DEPLOYED' : 'RETRACTED';
      this.gearTimer = setTimeout(() => {
        this.gearTimer = -1;
        this.finishOfflineGear(finalGear);
      }, 1200);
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
    } else if (actionId === 'set_mode_mining' || actionId === 'set_mode_salvage' || actionId === 'set_mode_flight' || actionId === 'set_mode_guns' || actionId === 'set_mode_quantum' || actionId === 'set_mode_scan' || actionId === 'set_mode_refuel') {
      const nextOp: string = actionId === 'set_mode_mining'
        ? 'MINING'
        : (actionId === 'set_mode_salvage'
          ? 'SALVAGE'
          : (actionId === 'set_mode_guns'
            ? 'COMBAT'
            : (actionId === 'set_mode_quantum'
              ? 'QT_NAV'
              : (actionId === 'set_mode_scan'
                ? 'SCANNING'
                : (actionId === 'set_mode_refuel' ? 'REFUEL' : 'FLIGHT')))));
      if (nextOp === 'MINING' || nextOp === 'SALVAGE') {
        this.activePage = 'work';
      } else if (this.activePage === 'work') {
        this.activePage = 'mfd';
      }
      const curActor = this.frame.actor;
      this.frame = {
        type: this.frame.type,
        ts: Date.now(),
        annunciators: this.frame.annunciators,
        vehicle: this.frame.vehicle,
        weapons: this.frame.weapons,
        powerGrid: this.frame.powerGrid,
        actor: {
          playerName: curActor.playerName,
          locomotion: curActor.locomotion,
          crewRole: curActor.crewRole,
          operatorMode: nextOp,
          healthPct: curActor.healthPct,
          oxygenPct: curActor.oxygenPct,
          hungerPct: curActor.hungerPct,
          thirstPct: curActor.thirstPct,
          bodyTempC: curActor.bodyTempC,
          heartRateBpm: curActor.heartRateBpm,
          gravityG: curActor.gravityG,
          pressureAtm: curActor.pressureAtm,
          intoxLevel: curActor.intoxLevel,
          externalTempC: curActor.externalTempC,
          radiationRate: curActor.radiationRate,
          breathable: curActor.breathable,
          locationPath: curActor.locationPath,
          jurisdiction: curActor.jurisdiction,
          armisticeZone: curActor.armisticeZone,
          crimeStat: curActor.crimeStat,
          uecBalance: curActor.uecBalance,
          contractTitle: curActor.contractTitle,
          contractObjective: curActor.contractObjective,
          contractCompleted: curActor.contractCompleted,
          contractTotal: curActor.contractTotal,
          contractEtaSec: curActor.contractEtaSec
        }
      };
      return;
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
        transformState: actionId === 'toggle_transform' ? (v.transformState === 'DEPLOYED' ? 'RETRACTED' : 'DEPLOYED') : v.transformState,
        isLanded: v.isLanded,
        flight: v.flight,
        ifcs: {
          coupled: nextCpl,
          esp: nextEsp,
          gSafe: nextGSafe,
          cruise: nextCruise,
          speedLimiter: nextLim,
          proximityAssist: nextProx,
          nightVision: nextNv,
          advancedHudScm: actionId === 'toggle_advanced_hud' ? !v.ifcs.advancedHudScm : v.ifcs.advancedHudScm,
          advancedHudNav: actionId === 'toggle_advanced_hud' ? !v.ifcs.advancedHudNav : v.ifcs.advancedHudNav,
          gravityComp: actionId === 'toggle_grav_comp' ? !v.ifcs.gravityComp : v.ifcs.gravityComp,
          windComp: actionId === 'toggle_wind_comp' ? !v.ifcs.windComp : v.ifcs.windComp,
          stability: actionId === 'toggle_stability' ? !v.ifcs.stability : v.ifcs.stability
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

  private finishOfflineGear(targetState: string): void {
    const v = this.frame.vehicle;
    this.frame = {
      type: this.frame.type,
      ts: Date.now(),
      annunciators: this.frame.annunciators,
      vehicle: {
        name: v.name,
        manufacturer: v.manufacturer,
        healthPct: v.healthPct,
        lightsOn: v.lightsOn,
        doorsOpen: v.doorsOpen,
        doorsLocked: v.doorsLocked,
        masterMode: v.masterMode,
        masterModeSpooled: v.masterModeSpooled,
        gearState: targetState,
        vtolState: v.vtolState,
        transformState: v.transformState,
        isLanded: v.isLanded,
        flight: v.flight,
        ifcs: v.ifcs,
        quantum: v.quantum,
        shields: v.shields,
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
    if (key === 'shields') return p.shieldGenerators || p.shieldEmitters;
    if (key === 'shieldGenerators') return p.shieldGenerators;
    return p.shieldEmitters;
  }

  private buildPowerFrame(key: string, nextVal: boolean, baseFrame: TelemetryFrame): TelemetryFrame {
    const p: PowerBoolState = baseFrame.vehicle.powerBool;
    const nextBool: PowerBoolState = {
      powerplants: key === 'powerplants' ? nextVal : p.powerplants,
      engines: key === 'engines' ? nextVal : p.engines,
      weapons: key === 'weapons' ? nextVal : p.weapons,
      coolers: key === 'coolers' ? nextVal : p.coolers,
      lifeSupport: key === 'lifeSupport' ? nextVal : p.lifeSupport,
      gravityGenerators: key === 'gravityGenerators' ? nextVal : p.gravityGenerators,
      sensors: key === 'sensors' ? nextVal : p.sensors,
      shieldGenerators: (key === 'shieldGenerators' || key === 'shields') ? nextVal : p.shieldGenerators,
      shieldEmitters: (key === 'shieldEmitters' || key === 'shields') ? nextVal : p.shieldEmitters
    };
    const v = baseFrame.vehicle;
    return {
      type: baseFrame.type,
      ts: baseFrame.ts,
      annunciators: {
        pwr: nextBool.powerplants ? 'NOMINAL' : 'OFF',
        wpn: nextBool.weapons ? 'NOMINAL' : 'OFF',
        thr: nextBool.engines ? 'NOMINAL' : 'OFF',
        shld: (nextBool.shieldGenerators || nextBool.shieldEmitters) ? 'NOMINAL' : 'OFF',
        cool: nextBool.coolers ? 'NOMINAL' : 'MINOR_FLASHING',
        qdrv: baseFrame.annunciators.qdrv,
        radr: nextBool.sensors ? 'NOMINAL' : 'OFF',
        prox: baseFrame.annunciators.prox,
        hit: baseFrame.annunciators.hit,
        misl: baseFrame.annunciators.misl
      },
      vehicle: {
        name: v.name, manufacturer: v.manufacturer, healthPct: v.healthPct,
        lightsOn: v.lightsOn, doorsOpen: v.doorsOpen, doorsLocked: v.doorsLocked,
        masterMode: v.masterMode, masterModeSpooled: v.masterModeSpooled,
        gearState: v.gearState, vtolState: v.vtolState,
        transformState: v.transformState, isLanded: v.isLanded,
        flight: v.flight, ifcs: v.ifcs, quantum: v.quantum, shields: v.shields,
        powerBool: nextBool
      },
      weapons: baseFrame.weapons,
      powerGrid: baseFrame.powerGrid,
      actor: baseFrame.actor
    };
  }

  private applyPendingPowerOverrides(incoming: TelemetryFrame): TelemetryFrame {
    const nowMs: number = Date.now();
    const keys: string[] = ['powerplants', 'engines', 'weapons', 'shields'];
    let out: TelemetryFrame = incoming;
    for (let i = 0; i < keys.length; i++) {
      const k: string = keys[i];
      const until: number = this.pendingPowerUntil[k] ?? 0;
      if (until <= nowMs) {
        continue;
      }
      const target: boolean = this.pendingPowerVal[k] ?? false;
      const p: PowerBoolState = out.vehicle.powerBool;
      const liveVal: boolean = k === 'powerplants'
        ? p.powerplants
        : (k === 'engines' ? p.engines : (k === 'weapons' ? p.weapons : (p.shieldGenerators || p.shieldEmitters)));
      if (liveVal === target) {
        this.pendingPowerUntil[k] = 0;
      } else {
        out = this.buildPowerFrame(k, target, out);
      }
    }
    return out;
  }

  private handleTogglePowerBool(key: string): void {
    const nextVal: boolean = !this.getPowerBool(key);
    // Apply optimistic UI state immediately so live game latency never leaves button stuck
    this.pendingPowerVal[key] = nextVal;
    this.pendingPowerUntil[key] = Date.now() + 1800;
    this.frame = this.buildPowerFrame(key, nextVal, this.frame);
    if (this.connStatus === 'CONNECTED' && this.client) {
      this.client.setPowerBool(key, nextVal);
      return;
    }
  }

  private disabledPipIds(): string[] {
    const out: string[] = [];
    const p: PowerBoolState = this.frame.vehicle.powerBool;
    if (!p.powerplants) {
      return ['weapons', 'shields', 'thrusters', 'coolers', 'radar', 'life'];
    }
    if (!p.weapons) {
      out.push('weapons');
    }
    if (!p.shieldGenerators || !p.shieldEmitters) {
      out.push('shields');
    }
    if (!p.engines) {
      out.push('thrusters');
    }
    if (!p.coolers) {
      out.push('coolers');
    }
    if (!p.sensors) {
      out.push('radar');
    }
    if (!p.lifeSupport) {
      out.push('life');
    }
    return out;
  }

  private onlineBreakerCount(): number {
    const p: PowerBoolState = this.frame.vehicle.powerBool;
    let n: number = 0;
    if (p.powerplants) n++;
    if (p.engines) n++;
    if (p.weapons) n++;
    if (p.coolers) n++;
    if (p.lifeSupport) n++;
    if (p.gravityGenerators) n++;
    if (p.sensors) n++;
    if (p.shieldGenerators) n++;
    if (p.shieldEmitters) n++;
    return n;
  }

  private handleAdjustPip(poolId: string, delta: number): void {
    if (this.disabledPipIds().indexOf(poolId) !== -1) {
      return;
    }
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
            .fontSize(10)
            .fontColor(this.frame.actor.breathable ? '#6CE3AA' : '#F6BC66')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(this.frame.actor.breathable ? '#0B2119' : '#261805')
            .border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: this.frame.actor.breathable ? '#33C784' : '#E89A2C' })
          if (this.frame.actor.armisticeZone) {
            Text('ARMISTICE')
              .fontSize(10)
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
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
        }

        Blank()

        Text(`CS ${this.frame.actor.crimeStat}`)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.frame.actor.crimeStat > 0 ? '#DF3E47' : '#33C784')

        if (this.activePage !== 'foot') {
          Text(`${this.frame.vehicle.masterMode}${this.frame.vehicle.masterModeSpooled ? ' · RDY' : ' · SPL'}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.masterModeColor())
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#081824')
            .border({ width: 1, color: this.masterModeColor() })
            .onClick(() => {
              triggerHapticTick(15);
              this.handleAction('cycle_master_mode');
            })
        }

        Text('关于')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#7FA7B8')
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#0B1722')
          .border({ width: 1, color: '#1E4357' })
          .onClick(() => {
            triggerHapticTick(12);
            this.privacyIsFirstLaunch = false;
            this.showPrivacyModal = true;
          })

        Text('DBG')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.showDebug ? '#000000' : '#7FA7B8')
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor(this.showDebug ? '#E89A2C' : '#0B1722')
          .border({ width: 1, color: this.showDebug ? '#E89A2C' : '#1E4357' })
          .onClick(() => {
            triggerHapticTick(12);
            this.showDebug = !this.showDebug;
          })

        Text(this.connStatus === 'CONNECTED'
          ? this.sourceName.toUpperCase()
          : (this.connStatus === 'CONNECTING' ? 'WAIT' : (this.connStatus === 'ERROR' ? 'ERR' : 'LINK')))
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.connStatus === 'CONNECTED'
            ? '#6CE3AA'
            : (this.connStatus === 'ERROR' ? '#FF8088' : (this.connStatus === 'CONNECTING' ? '#F6BC66' : '#89C2D4')))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#0B1722')
          .border({
            width: 1,
            color: this.connStatus === 'CONNECTED'
              ? '#33C784'
              : (this.connStatus === 'ERROR' ? '#DF3E47' : (this.connStatus === 'CONNECTING' ? '#E89A2C' : '#24526B'))
          })
          .onClick(() => {
            triggerHapticTick(12);
            if (this.showSettings) {
              this.dismissInputFocus();
            }
            this.showSettings = !this.showSettings;
          })

        if (this.titleBtnRightVp > 0) {
          // Leave room for native min/max/close buttons (parent Column has right: 8vp, Row has space: 8vp)
          Row().width(Math.max(0, this.titleBtnRightVp - 8))
        }
      }
      .width('100%')
      .constraintSize({
        minHeight: this.titleBtnBottomVp > 0
          ? Math.max(24, this.titleBtnBottomVp - Math.max(8, this.safeTopVp))
          : 0
      })
      .alignItems(VerticalAlign.Center)

      if (this.activePage !== 'foot') {
        Row({ space: 4 }) {
          AnnunciatorLamp({ label: 'PWR', status: this.frame.annunciators.pwr, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'WPN', status: this.frame.annunciators.wpn, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'THR', status: this.frame.annunciators.thr, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'SHLD', status: this.frame.annunciators.shld, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'COOL', status: this.frame.annunciators.cool, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'QDRV', status: this.frame.annunciators.qdrv, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'RADR', status: this.frame.annunciators.radr, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'PROX', status: this.frame.annunciators.prox, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'HIT', status: this.frame.annunciators.hit, flashPhase: this.flashPhase }).layoutWeight(1)
          AnnunciatorLamp({ label: 'MISL', status: this.frame.annunciators.misl, flashPhase: this.flashPhase }).layoutWeight(1)
        }
        .width('100%')
      }

      if (this.showSettings) {
        Column({ space: 4 }) {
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
              .defaultFocus(false)
              .enterKeyType(EnterKeyType.Go)
              .onChange((val: string) => {
                this.bridgeUrl = val;
              })
              .onSubmit(() => {
                this.dismissInputFocus();
                this.saveBridgeUrl(this.bridgeUrl);
                if (this.client) {
                  this.client.connect(this.bridgeUrl);
                }
              })
            Button(this.connStatus === 'CONNECTED'
              ? '断开'
              : (this.connStatus === 'CONNECTING' ? '取消' : '连接'))
              .height(30)
              .fontSize(11)
              .fontColor('#E0F7FC')
              .backgroundColor(this.connStatus === 'CONNECTED' ? '#311216' : '#123548')
              .borderRadius(0)
              .border({ width: 1, color: this.connStatus === 'CONNECTED' ? '#DF3E47' : '#2DC4E4' })
              .onClick(() => {
                triggerHapticTick(15);
                this.dismissInputFocus();
                if (!this.client) return;
                if (this.connStatus === 'CONNECTED' || this.connStatus === 'CONNECTING') {
                  this.client.disconnect();
                } else {
                  this.saveBridgeUrl(this.bridgeUrl);
                  this.client.connect(this.bridgeUrl);
                }
              })
            Button('收起')
              .height(30)
              .fontSize(11)
              .fontColor('#9EC4D4')
              .backgroundColor('#0B1722')
              .borderRadius(0)
              .border({ width: 1, color: '#24526B' })
              .onClick(() => {
                triggerHapticTick(12);
                this.dismissInputFocus();
                this.showSettings = false;
              })
          }
          .width('100%')

          Row({ space: 6 }) {
            Text(this.connStatus)
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.connStatus === 'CONNECTED'
                ? '#6CE3AA'
                : (this.connStatus === 'ERROR' ? '#FF8088' : (this.connStatus === 'CONNECTING' ? '#F6BC66' : '#7FA7B8')))
            Text(this.lastFeedback.length > 0 ? this.lastFeedback : '请填 PC 局域网 IP（不要填 127.0.0.1），并确保防火墙放行 TCP 29430')
              .fontSize(10)
              .fontColor(this.connStatus === 'ERROR' ? '#FFA8AD' : '#7FA7B8')
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')

          Row({ space: 6 }) {
            Text('PC 桥接端:')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor('#6CA4BA')
            Text(this.bridgeReleaseUrl)
              .fontSize(10)
              .fontColor('#33C784')
              .decoration({ type: TextDecorationType.Underline, color: '#33C784' })
              .copyOption(CopyOptions.LocalDevice)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => {
                triggerHapticTick(12);
                this.openBridgeDownload();
              })
            Button('下载页')
              .height(22)
              .fontSize(10)
              .fontColor('#6CE3AA')
              .backgroundColor('#0B2119')
              .borderRadius(0)
              .border({ width: 1, color: '#33C784' })
              .onClick(() => {
                triggerHapticTick(12);
                this.openBridgeDownload();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
      }

      if (this.showDebug) {
        Row({ space: 6 }) {
          Button('QT DEMO').height(24).fontSize(10).borderRadius(0).backgroundColor('#1A2D3C').fontColor('#BCECF7')
            .onClick(() => { triggerHapticTick(12); this.handleAction('cycle_qt'); })
          Button('MISL DEMO').height(24).fontSize(10).borderRadius(0).backgroundColor('#311216').fontColor('#FFA8AD')
            .onClick(() => { triggerHapticTick(12); this.handleAction('toggle_missile'); })
          Button('HIT DEMO').height(24).fontSize(10).borderRadius(0).backgroundColor('#2B1B08').fontColor('#F6BC66')
            .onClick(() => { triggerHapticTick(12); this.handleAction('simulate_hit'); })
          if (this.connStatus === 'CONNECTED') {
            Button('SHIP').height(24).fontSize(10).borderRadius(0).backgroundColor('#1A2D3C').fontColor('#BCECF7')
              .onClick(() => { triggerHapticTick(12); this.handleAction('cycle_ship'); })
          }
          if (this.lastFeedback.length > 0) {
            Text(this.lastFeedback).fontSize(10).fontColor('#5D92A6').layoutWeight(1).maxLines(1)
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

  private isAltOutOfRange(meters: number, isRadar: boolean): boolean {
    if (!Number.isFinite(meters)) {
      return true;
    }
    if (isRadar) {
      return meters < 0 || meters >= 1000000;
    }
    return meters <= -999999 || Math.abs(meters) >= 1000000000;
  }

  private formatAlt(meters: number, isRadar: boolean): string {
    if (this.isAltOutOfRange(meters, isRadar)) {
      return '超出范围';
    }
    if (Math.abs(meters) >= 10000) {
      return `${(meters / 1000).toFixed(1)}km`;
    }
    return `${Math.round(meters)}m`;
  }

  @Builder
  FlightCard() {
    Column() {
      Row() {
        Row({ space: 6 }) {
          Row().width(4).height(12).backgroundColor('#2DC4E4')
          Text('FLIGHT / 飞行仪表')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#69CFE6')
            .letterSpacing(1.2)
        }
        Blank()
        Text(`HDG ${Math.round(this.frame.vehicle.flight.headingDeg)}°`)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor('#A6E0ED')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor('#0A1A26')
      .border({ width: { bottom: 1 }, color: '#1A3F54' })
      Column({ space: 8 }) {
        // In-game style scrolling compass tape (flattened, exact 16vp bold fonts retained)
        Column() {
          CompassTapeGauge({ headingDeg: this.frame.vehicle.flight.headingDeg })
        }
        .width('100%')
        .height(62)

        // Hero Speed Arc fills its full available space in BOTH landscape and portrait
        Row({ space: 8 }) {
          Column() {
            SpeedArcGauge({
              speedMps: this.frame.vehicle.flight.speedMps,
              scmMps: this.frame.vehicle.flight.scmMps,
              isNav: this.frame.vehicle.masterMode === 'NAV',
              isQt: this.frame.vehicle.quantum.state === 'TRAVELING',
              bigNumberOnly: this.speedBigOnly,
              onToggleMode: () => {
                this.speedModeManuallySet = true;
                this.speedBigOnly = !this.speedBigOnly;
              }
            })
          }
          .layoutWeight(1.22)
          .height('100%')
          .padding(2)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)

          Column({ space: 5 }) {
            Row({ space: 5 }) {
              Column({ space: 2 }) {
                Text('ALT 海高')
                  .width('100%').minFontSize(10).maxFontSize(11.5).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Medium).fontColor('#6CA4BA').textAlign(TextAlign.Center)
                Text(this.formatAlt(this.frame.vehicle.flight.altitudeM, false))
                  .width('100%')
                  .minFontSize(10)
                  .maxFontSize(this.isAltOutOfRange(this.frame.vehicle.flight.altitudeM, false) ? 15 : 22)
                  .maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.isAltOutOfRange(this.frame.vehicle.flight.altitudeM, false) ? '#8CA6B5' : '#E6FAFF')
                  .textAlign(TextAlign.Center)
              }
              .layoutWeight(1).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 3, right: 3, top: 2, bottom: 2 })
              .backgroundColor('#03080D').border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: '#1F4D66' })

              Column({ space: 2 }) {
                Text('RAD 雷高')
                  .width('100%').minFontSize(10).maxFontSize(11.5).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Medium).fontColor('#6CA4BA').textAlign(TextAlign.Center)
                Text(this.formatAlt(this.frame.vehicle.flight.radarAltitudeM, true))
                  .width('100%')
                  .minFontSize(10)
                  .maxFontSize(this.isAltOutOfRange(this.frame.vehicle.flight.radarAltitudeM, true) ? 15 : 22)
                  .maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.isAltOutOfRange(this.frame.vehicle.flight.radarAltitudeM, true) ? '#8CA6B5' : '#E6FAFF')
                  .textAlign(TextAlign.Center)
              }
              .layoutWeight(1).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 3, right: 3, top: 2, bottom: 2 })
              .backgroundColor('#03080D').border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: '#1F4D66' })
            }
            .layoutWeight(1).width('100%')

            Row({ space: 5 }) {
              Column({ space: 2 }) {
                Text('VSI 升降')
                  .width('100%').minFontSize(10).maxFontSize(11.5).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Medium).fontColor('#6CA4BA').textAlign(TextAlign.Center)
                Text(`${this.frame.vehicle.flight.vsiMps >= 0 ? '+' : ''}${this.frame.vehicle.flight.vsiMps.toFixed(1)}`)
                  .width('100%').minFontSize(10).maxFontSize(22).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Bold).fontColor('#5CD9A2').textAlign(TextAlign.Center)
              }
              .layoutWeight(1).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 3, right: 3, top: 2, bottom: 2 })
              .backgroundColor('#03080D').border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: '#1F4D66' })

              Column({ space: 2 }) {
                Text('G / PEAK')
                  .width('100%').minFontSize(10).maxFontSize(11.5).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Medium).fontColor('#6CA4BA').textAlign(TextAlign.Center)
                Text(`${this.frame.vehicle.flight.gCurrent.toFixed(1)}/${this.frame.vehicle.flight.gPeak.toFixed(1)}`)
                  .width('100%').minFontSize(10).maxFontSize(21).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Bold).fontColor('#F0AD4E').textAlign(TextAlign.Center)
              }
              .layoutWeight(1).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 3, right: 3, top: 2, bottom: 2 })
              .backgroundColor('#03080D').border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: '#1F4D66' })
            }
            .layoutWeight(1).width('100%')

            Row({ space: 5 }) {
              Column({ space: 2 }) {
                Text('ATM 大气')
                  .width('100%').minFontSize(10).maxFontSize(11.5).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Medium).fontColor('#6CA4BA').textAlign(TextAlign.Center)
                Text(`${this.frame.vehicle.flight.atmosphericDensity.toFixed(2)}`)
                  .width('100%').minFontSize(10).maxFontSize(21).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Bold).fontColor('#BEEBF5').textAlign(TextAlign.Center)
              }
              .layoutWeight(1).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 3, right: 3, top: 2, bottom: 2 })
              .backgroundColor('#03080D').border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: '#1F4D66' })

              Column({ space: 2 }) {
                Text('ROLE 岗位')
                  .width('100%').minFontSize(10).maxFontSize(11.5).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Medium).fontColor('#6CA4BA').textAlign(TextAlign.Center)
                Text(this.frame.actor.crewRole)
                  .width('100%').minFontSize(10).maxFontSize(18).maxLines(1)
                  .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                  .fontWeight(FontWeight.Bold).fontColor('#2DC4E4').textAlign(TextAlign.Center)
              }
              .layoutWeight(1).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 4, right: 4, top: 2, bottom: 2 })
              .backgroundColor('#03080D').border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: '#1F4D66' })
            }
            .layoutWeight(1).width('100%')
          }
          .layoutWeight(0.95)
          .height('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // Compact segmented HYD / QTF / BST bars
        Row({ space: 5 }) {
          Column({ space: 3 }) {
            Row() {
              Text('HYD').fontSize(10.5).fontWeight(FontWeight.Bold).fontColor('#6CA4BA')
              Blank()
              Text(`${Math.round(this.frame.vehicle.flight.hydrogenPct)}%`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#BEEBF5')
            }.width('100%')
            SegmentedHudBar({ percent: this.frame.vehicle.flight.hydrogenPct, segments: 10, barColor: '#2DC4E4', barHeight: 7 })
          }
          .layoutWeight(1).padding(6).backgroundColor('#03080D').border({ width: 1, color: '#143044' })

          Column({ space: 3 }) {
            Row() {
              Text('QTF').fontSize(10.5).fontWeight(FontWeight.Bold).fontColor('#6CA4BA')
              Blank()
              Text(`${Math.round(this.frame.vehicle.flight.quantumPct)}%`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#BEEBF5')
            }.width('100%')
            SegmentedHudBar({ percent: this.frame.vehicle.flight.quantumPct, segments: 10, barColor: '#38AEE8', barHeight: 7 })
          }
          .layoutWeight(1).padding(6).backgroundColor('#03080D').border({ width: 1, color: '#143044' })

          Column({ space: 3 }) {
            Row() {
              Text('BST').fontSize(10.5).fontWeight(FontWeight.Bold).fontColor('#A87A2A')
              Blank()
              Text(`${Math.round(this.frame.vehicle.flight.boostReservesPct)}%`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#F0AD4E')
            }.width('100%')
            SegmentedHudBar({ percent: this.frame.vehicle.flight.boostReservesPct, segments: 10, barColor: '#E89A2C', barHeight: 7 })
          }
          .layoutWeight(1).padding(6).backgroundColor('#03080D').border({ width: 1, color: '#143044' })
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

  private quantumTargetLabel(): string {
    const q = this.frame.vehicle.quantum;
    if (q.destination.length > 0) {
      return 'NAV TARGET';
    }
    if (q.state === 'TRAVELING' || q.calibrationPct > 0) {
      return this.frame.actor.contractTitle.length > 0 ? 'MISSION BEACON · 任务信标' : 'QT MARKER · 量子信标';
    }
    if (q.state === 'ALIGNING') {
      return 'QT DRIVE · 充能中';
    }
    if (q.state === 'COOLDOWN') {
      return 'QT DRIVE · 冷却中';
    }
    return 'NAV TARGET';
  }

  private quantumTargetText(): string {
    const q = this.frame.vehicle.quantum;
    if (q.destination.length > 0) {
      return q.destination;
    }
    if (q.state === 'TRAVELING' || q.calibrationPct > 0) {
      return this.frame.actor.contractTitle.length > 0 ? this.frame.actor.contractTitle : '已锁定信标';
    }
    if (q.state === 'ALIGNING') {
      return '充能就绪中';
    }
    if (q.state === 'COOLDOWN') {
      return '冷却中';
    }
    return 'NO LOCK';
  }

  private quantumRightLabel(): string {
    const q = this.frame.vehicle.quantum;
    if (q.state === 'TRAVELING') {
      return 'ETA';
    }
    if (q.state === 'COOLDOWN') {
      return 'STATUS';
    }
    if (q.state === 'ALIGNING' && q.calibrationPct >= 100 && q.remainingDistanceM <= 0) {
      return 'STATUS';
    }
    return 'DIST';
  }

  private quantumRightText(): string {
    const q = this.frame.vehicle.quantum;
    if (q.state === 'TRAVELING') {
      return `${Math.round(q.etaSec)}s`;
    }
    if (q.state === 'COOLDOWN') {
      return q.etaSec > 0 ? `${Math.round(q.etaSec)}s` : '--';
    }
    if (q.remainingDistanceM > 0) {
      return `${(q.remainingDistanceM / 1000000000).toFixed(1)}M km`;
    }
    if (q.state === 'ALIGNING' && q.calibrationPct >= 100) {
      return 'LOCKED';
    }
    return '--';
  }

  @Builder
  QuantumCard() {
    Column() {
      Row() {
        Row({ space: 6 }) {
          Row().width(4).height(11).backgroundColor('#2DC4E4')
          Text('QDRV / 量子跃迁')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor('#69CFE6')
            .letterSpacing(1.1)
        }
        Blank()
        Text(`${this.frame.vehicle.masterMode}${this.frame.actor.operatorMode === 'QT_NAV' ? '·QT' : ''} · ${this.frame.vehicle.quantum.state}`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.frame.vehicle.quantum.state === 'TRAVELING' ? '#2DC4E4' : ((this.frame.vehicle.quantum.state === 'ALIGNING' || this.frame.vehicle.quantum.state === 'COOLDOWN') ? '#E89A2C' : (this.frame.vehicle.masterMode === 'NAV' ? '#33C784' : '#528096')))
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#0A1A26')
      .border({ width: { bottom: 1 }, color: '#1A3F54' })
      Column({ space: 4 }) {
        // 5-stage quantum state strip (real @Component widgets so active pill always tracks live telemetry)
        Row({ space: 3 }) {
          QuantumStatePillView({ label: 'OFF', active: this.frame.vehicle.quantum.state === 'OFF', accent: '#64748B' }).layoutWeight(1)
          QuantumStatePillView({ label: 'IDLE', active: this.frame.vehicle.quantum.state === 'IDLE', accent: '#33C784' }).layoutWeight(1)
          QuantumStatePillView({ label: 'ALIGN', active: this.frame.vehicle.quantum.state === 'ALIGNING', accent: '#E89A2C' }).layoutWeight(1)
          QuantumStatePillView({ label: 'JUMP', active: this.frame.vehicle.quantum.state === 'TRAVELING', accent: '#2DC4E4' }).layoutWeight(1)
          QuantumStatePillView({ label: 'COOL', active: this.frame.vehicle.quantum.state === 'COOLDOWN', accent: '#E89A2C' }).layoutWeight(1)
        }.width('100%')

        Row({ space: 8 }) {
          Column({ space: 1 }) {
            Text(this.quantumTargetLabel()).fontSize(13).fontColor(this.frame.vehicle.quantum.destination.length === 0 && (this.frame.vehicle.quantum.state === 'TRAVELING' || this.frame.vehicle.quantum.state === 'ALIGNING' || this.frame.vehicle.quantum.state === 'COOLDOWN') ? '#E89A2C' : '#5B8FA6').maxLines(1)
            Text(this.quantumTargetText())
              .fontSize(15).fontWeight(FontWeight.Bold)
              .fontColor(this.frame.vehicle.quantum.state === 'COOLDOWN' ? '#F0AD4E' : '#D8F5FC')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)

          Column({ space: 1 }) {
            Text(this.quantumRightLabel()).fontSize(13).fontColor(this.frame.vehicle.quantum.state === 'COOLDOWN' ? '#E89A2C' : '#5B8FA6')
            Text(this.quantumRightText())
              .fontSize(17).fontWeight(FontWeight.Bold)
              .fontColor(this.frame.vehicle.quantum.state === 'TRAVELING' ? '#2DC4E4' : (this.frame.vehicle.quantum.state === 'COOLDOWN' ? '#F0AD4E' : '#BEEBF5'))
              .maxLines(1)
          }.alignItems(HorizontalAlign.End)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 8, right: 8, top: 2, bottom: 2 })
        .backgroundColor('#03080D')
        .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: this.frame.vehicle.quantum.state === 'COOLDOWN' ? '#E89A2C' : '#1B4358' })

        Row({ space: 6 }) {
          Text('SPOOL').width(42).fontSize(10).fontWeight(FontWeight.Bold).fontColor('#6CA4BA')
          SegmentedHudBar({ percent: this.frame.vehicle.quantum.spoolPct, segments: 14, barColor: '#2DC4E4', barHeight: 7 })
            .layoutWeight(1)
          Text(`${Math.round(this.frame.vehicle.quantum.spoolPct)}%`).width(34).fontSize(10.5).fontWeight(FontWeight.Bold).textAlign(TextAlign.End).fontColor('#BEEBF5')
        }.width('100%')

        Row({ space: 6 }) {
          Text('CALIB').width(42).fontSize(10).fontWeight(FontWeight.Bold).fontColor('#A87A2A')
          SegmentedHudBar({ percent: this.frame.vehicle.quantum.calibrationPct, segments: 14, barColor: '#E89A2C', barHeight: 7 })
            .layoutWeight(1)
          Text(`${Math.round(this.frame.vehicle.quantum.calibrationPct)}%`).width(34).fontSize(10.5).fontWeight(FontWeight.Bold).textAlign(TextAlign.End).fontColor('#F0AD4E')
        }.width('100%')

        Row({ space: 7 }) {
          Text('LOC').fontSize(10.5).fontWeight(FontWeight.Bold).fontColor('#2DC4E4')
          Text(this.frame.actor.locationPath.length > 0 ? this.frame.actor.locationPath : '区域未知')
            .fontSize(13.5)
            .fontWeight(FontWeight.Bold)
            .lineHeight(18)
            .fontColor(this.frame.actor.locationPath.length > 0 ? '#E6FAFF' : '#7D9FB0')
            .layoutWeight(1)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')
        .padding({ left: 8, right: 8, top: 5, bottom: 5 })
        .backgroundColor('#03080D')
        .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
      }
      .layoutWeight(1)
      .width('100%')
      .padding(6)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  @Builder
  MissionCard() {
    Column() {
      Row() {
        Row({ space: 6 }) {
          Row().width(4).height(11).backgroundColor('#E89A2C')
          Text('CONTRACT / 当前任务')
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F0AD4E')
            .letterSpacing(1.1)
        }
        Blank()
        Text(this.frame.actor.contractTotal > 0
          ? `${this.frame.actor.contractCompleted}/${this.frame.actor.contractTotal}${this.frame.actor.contractEtaSec > 0 ? ` · T-${Math.max(1, Math.round(this.frame.actor.contractEtaSec / 60))}m` : ''}`
          : 'NO CONTRACT')
          .fontSize(10.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.frame.actor.contractTitle.length > 0 ? '#F0AD4E' : '#528096')
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#14110A')
      .border({ width: { bottom: 1 }, color: '#4A3410' })

      Column({ space: 4 }) {
        Text(this.frame.actor.contractTitle.length > 0 ? this.frame.actor.contractTitle : '暂无追踪任务')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.frame.actor.contractTitle.length > 0 ? '#F7E7C8' : '#5C7685')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(this.frame.actor.contractObjective.length > 0 ? this.frame.actor.contractObjective : '在游戏合同界面追踪任务后将在此实时显示')
          .fontSize(11.5)
          .fontColor(this.frame.actor.contractObjective.length > 0 ? '#B7D4DF' : '#4C6675')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .layoutWeight(1)

        if (this.frame.actor.contractTotal > 0) {
          SegmentedHudBar({
            percent: (this.frame.actor.contractCompleted / this.frame.actor.contractTotal) * 100,
            segments: 14,
            barColor: '#E89A2C',
            barHeight: 6
          })
        }
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 9, right: 9, top: 6, bottom: 6 })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: this.frame.actor.contractTitle.length > 0 ? '#5C4012' : '#1B4358' })
  }

  @Builder
  DefenseCard() {
    Column() {
      Row() {
        Row({ space: 6 }) {
          Row().width(4).height(12).backgroundColor('#2DC4E4')
          Text('DEFENSE / 护盾与武器')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#69CFE6')
            .letterSpacing(1.2)
        }
        Blank()
        Text(`HULL ${Math.round(this.frame.vehicle.healthPct)}% · ${this.frame.vehicle.shields.facesPct.length}F`)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor('#A6E0ED')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor('#0A1A26')
      .border({ width: { bottom: 1 }, color: '#1A3F54' })
      Row({ space: 8 }) {
        // Hero Shield Wireframe Diagram auto-scales to fill panel height & width
        Column() {
          ShieldWireframeGauge({
            facesPct: this.frame.vehicle.shields.facesPct,
            hitFlash: this.frame.annunciators.hit === 'MAJOR_FLASHING'
          })
        }
        .layoutWeight(1.18)
        .height('100%')
        .padding(2)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        // Auxiliary defense / weapon / countermeasure / objective column (matched to FlightCard font sizes)
        Column({ space: 5 }) {
          Row({ space: 4 }) {
            Text(`SHLD ${Math.round(this.frame.vehicle.shields.levelPct)}%`)
              .layoutWeight(1).minFontSize(10).maxFontSize(19).maxLines(1)
              .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
              .fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
            Text(this.frame.weapons.gimbalsLocked ? 'GIMB' : 'FREE')
              .fontSize(10.5).fontWeight(FontWeight.Bold).fontColor('#F0AD4E').maxLines(1)
              .padding({ left: 5, right: 5, top: 2, bottom: 2 }).backgroundColor('#241705').border({ width: 1, color: '#8A5B14' })
          }
          .layoutWeight(1).width('100%').padding({ left: 7, right: 7 })
          .backgroundColor('#03080D').border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
          .alignItems(VerticalAlign.Center)

          Row({ space: 4 }) {
            Text(this.frame.weapons.presetName)
              .layoutWeight(1).minFontSize(10).maxFontSize(12.5).maxLines(1)
              .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontWeight(FontWeight.Bold).fontColor('#89C2D4')
            Text(`${this.frame.weapons.readyCount}/${this.frame.weapons.totalCount} RDY`)
              .fontSize(12.5).fontWeight(FontWeight.Bold).fontColor('#5CD9A2').maxLines(1)
          }
          .layoutWeight(1).width('100%').padding({ left: 7, right: 7 })
          .backgroundColor('#03080D').border({ width: 1, color: '#143044' })
          .alignItems(VerticalAlign.Center)

          Row({ space: 5 }) {
            Row({ space: 2 }) {
              Text('DCY').fontSize(11).fontWeight(FontWeight.Medium).fontColor('#A87A2A').maxLines(1)
              Text(`${this.frame.weapons.decoyCount}`)
                .layoutWeight(1).minFontSize(10).maxFontSize(20).maxLines(1)
                .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                .textAlign(TextAlign.End)
                .fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
            }
            .layoutWeight(1).height('100%').padding({ left: 6, right: 6 }).alignItems(VerticalAlign.Center)
            .backgroundColor('#03080D').border({ width: 1, color: '#143044' })

            Row({ space: 2 }) {
              Text('NSE').fontSize(11).fontWeight(FontWeight.Medium).fontColor('#5B8FA6').maxLines(1)
              Text(`${this.frame.weapons.noiseCount}`)
                .layoutWeight(1).minFontSize(10).maxFontSize(20).maxLines(1)
                .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                .textAlign(TextAlign.End)
                .fontWeight(FontWeight.Bold).fontColor('#D8F5FC')
            }
            .layoutWeight(1).height('100%').padding({ left: 6, right: 6 }).alignItems(VerticalAlign.Center)
            .backgroundColor('#03080D').border({ width: 1, color: '#143044' })
          }.layoutWeight(1).width('100%')

          Row({ space: 5 }) {
            Row({ space: 2 }) {
              Text('PORT').fontSize(10.5).fontWeight(FontWeight.Medium).fontColor('#5B8FA6').maxLines(1)
              Text(`${this.frame.vehicle.shields.facesPct.length >= 4 ? Math.round(this.frame.vehicle.shields.facesPct[2]) : Math.round(this.frame.vehicle.shields.levelPct)}%`)
                .layoutWeight(1).minFontSize(10).maxFontSize(16.5).maxLines(1)
                .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                .textAlign(TextAlign.End)
                .fontWeight(FontWeight.Bold).fontColor('#BEEBF5')
            }
            .layoutWeight(1).height('100%').padding({ left: 5, right: 5 }).alignItems(VerticalAlign.Center)
            .backgroundColor('#03080D').border({ width: 1, color: '#143044' })

            Row({ space: 2 }) {
              Text('STBD').fontSize(10.5).fontWeight(FontWeight.Medium).fontColor('#5B8FA6').maxLines(1)
              Text(`${this.frame.vehicle.shields.facesPct.length >= 4 ? Math.round(this.frame.vehicle.shields.facesPct[3]) : Math.round(this.frame.vehicle.shields.levelPct)}%`)
                .layoutWeight(1).minFontSize(10).maxFontSize(16.5).maxLines(1)
                .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                .textAlign(TextAlign.End)
                .fontWeight(FontWeight.Bold).fontColor('#BEEBF5')
            }
            .layoutWeight(1).height('100%').padding({ left: 5, right: 5 }).alignItems(VerticalAlign.Center)
            .backgroundColor('#03080D').border({ width: 1, color: '#143044' })
          }.layoutWeight(1).width('100%')

          Column({ space: 3 }) {
            Row() {
              Text(`OBJ ${this.frame.actor.contractCompleted}/${this.frame.actor.contractTotal}`)
                .fontSize(11).fontWeight(FontWeight.Medium).fontColor('#7DB6CB').layoutWeight(1).maxLines(1)
              Text(`T-${Math.round(this.frame.actor.contractEtaSec / 60)}m`).fontSize(11).fontWeight(FontWeight.Medium).fontColor('#E89A2C')
            }.width('100%')
            SegmentedHudBar({
              percent: this.frame.actor.contractTotal > 0 ? (this.frame.actor.contractCompleted / this.frame.actor.contractTotal) * 100 : 0,
              segments: 10, barColor: '#E89A2C', barHeight: 5
            })
          }
          .layoutWeight(1).width('100%').padding({ left: 7, right: 7 }).justifyContent(FlexAlign.Center)
          .backgroundColor('#03080D').border({ width: 1, color: '#143044' })
        }
        .layoutWeight(0.95)
        .height('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 3, right: 6, top: 5, bottom: 5 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  private gearLedMode(): string {
    const g: string = this.frame.vehicle.gearState;
    if (g === 'DEPLOYING' || g === 'RETRACTING') {
      return 'transition';
    }
    if (g === 'DEPLOYED') {
      return 'on';
    }
    return 'off';
  }

  private gearSubLabel(): string {
    const g: string = this.frame.vehicle.gearState;
    if (g === 'RETRACTED') {
      return 'UP';
    }
    if (g === 'DEPLOYED') {
      return 'DOWN';
    }
    return g;
  }

  @Builder
  ControlsCard() {
    Column() {
      this.PanelHeader('CONTROLS / 飞控', 'ACTION')
      Column({ space: 6 }) {
        // Primary controls + tall double-height PING single-tap button
        Row({ space: 6 }) {
          Column({ space: 6 }) {
            Row({ space: 5 }) {
              CockpitButton({
                title: 'GEAR',
                subtitle: this.gearSubLabel(),
                active: this.frame.vehicle.gearState === 'DEPLOYED',
                ledMode: this.gearLedMode(),
                flashPhase: this.flashPhase,
                accent: '#33C784',
                titleSize: this.isLandscape ? 14.5 : 13.5,
                subSize: 13,
                onPress: () => { this.handleAction('toggle_gear'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'VTOL',
                subtitle: this.frame.vehicle.vtolState === 'DEPLOYED' ? 'ON' : 'OFF',
                active: this.frame.vehicle.vtolState === 'DEPLOYED',
                ledMode: this.frame.vehicle.vtolState === 'DEPLOYED' ? 'on' : 'off',
                accent: '#2DC4E4',
                titleSize: this.isLandscape ? 14.5 : 13.5,
                subSize: 13,
                onPress: () => { this.handleAction('toggle_vtol'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'XFORM',
                subtitle: this.frame.vehicle.transformState === 'DEPLOYED' ? 'EXT' : (this.frame.vehicle.transformState === 'RETRACTED' ? 'STD' : 'MOV'),
                active: this.frame.vehicle.transformState === 'DEPLOYED',
                ledMode: (this.frame.vehicle.transformState === 'DEPLOYING' || this.frame.vehicle.transformState === 'RETRACTING')
                  ? 'transition'
                  : (this.frame.vehicle.transformState === 'DEPLOYED' ? 'on' : 'off'),
                flashPhase: this.flashPhase,
                accent: '#2DC4E4',
                titleSize: this.isLandscape ? 14 : 13,
                subSize: 13,
                onPress: () => { this.handleAction('toggle_transform'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')

            Row({ space: 5 }) {
              CockpitButton({
                title: 'LIGHTS',
                subtitle: this.frame.vehicle.lightsOn ? 'ON' : 'OFF',
                active: this.frame.vehicle.lightsOn,
                ledMode: this.frame.vehicle.lightsOn ? 'on' : 'off',
                accent: '#2DC4E4',
                titleSize: this.isLandscape ? 14 : 13,
                subSize: 13,
                onPress: () => { this.handleAction('toggle_lights'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'NV',
                subtitle: this.frame.vehicle.ifcs.nightVision ? 'ON' : 'OFF',
                active: this.frame.vehicle.ifcs.nightVision,
                ledMode: this.frame.vehicle.ifcs.nightVision ? 'on' : 'off',
                accent: '#33C784',
                titleSize: this.isLandscape ? 14.5 : 13.5,
                subSize: 13,
                onPress: () => { this.handleAction('toggle_nv'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'ADV\nHUD',
                subtitle: (this.frame.vehicle.masterMode === 'NAV' ? this.frame.vehicle.ifcs.advancedHudNav : this.frame.vehicle.ifcs.advancedHudScm) ? 'ON' : 'OFF',
                active: this.frame.vehicle.masterMode === 'NAV' ? this.frame.vehicle.ifcs.advancedHudNav : this.frame.vehicle.ifcs.advancedHudScm,
                ledMode: (this.frame.vehicle.masterMode === 'NAV' ? this.frame.vehicle.ifcs.advancedHudNav : this.frame.vehicle.ifcs.advancedHudScm) ? 'on' : 'off',
                accent: '#2DC4E4',
                titleSize: this.isLandscape ? 13 : 12.5,
                subSize: 13,
                onPress: () => { this.handleAction('toggle_advanced_hud'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')
          }.layoutWeight(2.35).height('100%')

          // Large dedicated single-tap aerospace PING pushbutton
          CockpitButton({
            title: 'PING',
            subtitle: 'SCAN',
            iconSymbol: '◎',
            iconSize: 28,
            titleSize: 18,
            subSize: 13,
            active: true,
            ledMode: this.frame.annunciators.misl === 'MAJOR_FLASHING' ? 'alert' : 'on',
            flashPhase: this.flashPhase,
            accent: '#2DC4E4',
            isPrimary: true,
            onPress: () => { this.handleAction('v_invoke_ping', 0); }
          }).layoutWeight(1).height('100%')
        }
        .layoutWeight(2)
        .width('100%')

        Row({ space: 6 }) {
          CockpitButton({
            title: 'DOORS',
            subtitle: this.frame.vehicle.doorsOpen ? 'OPEN' : 'SHUT',
            active: this.frame.vehicle.doorsOpen,
            ledMode: this.frame.vehicle.doorsOpen ? 'warn' : 'off',
            accent: '#E89A2C',
            titleSize: this.isLandscape ? 15.5 : 14,
            subSize: 13,
            onPress: () => { this.handleAction('toggle_doors'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'LOCK',
            subtitle: this.frame.vehicle.doorsLocked ? 'LCKD' : 'FREE',
            active: this.frame.vehicle.doorsLocked,
            ledMode: this.frame.vehicle.doorsLocked ? 'on' : 'off',
            accent: '#2DC4E4',
            titleSize: this.isLandscape ? 15.5 : 14,
            subSize: 13,
            onPress: () => { this.handleAction('toggle_lock'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'MODE',
            subtitle: this.frame.vehicle.masterMode,
            active: true,
            ledMode: this.frame.vehicle.masterModeSpooled ? 'on' : 'transition',
            flashPhase: this.flashPhase,
            accent: this.masterModeColor(),
            titleSize: this.isLandscape ? 15.5 : 14,
            subSize: 13,
            onPress: () => { this.handleAction('cycle_master_mode'); }
          }).layoutWeight(1).height('100%')
        }
        .layoutWeight(1)
        .width('100%')

        // IFCS toggles: direct CockpitButton instances with live LEDs
        Row({ space: 5 }) {
          CockpitButton({
            title: 'CPL', subtitle: this.isLandscape ? '耦合' : '',
            active: this.frame.vehicle.ifcs.coupled,
            ledMode: this.frame.vehicle.ifcs.coupled ? 'on' : 'off',
            accent: '#2DC4E4', titleSize: this.isLandscape ? 15 : 14, subSize: 13,
            onPress: () => { this.handleAction('toggle_coupled'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'ESP', subtitle: this.isLandscape ? '精度' : '',
            active: this.frame.vehicle.ifcs.esp,
            ledMode: this.frame.vehicle.ifcs.esp ? 'on' : 'off',
            accent: '#2DC4E4', titleSize: this.isLandscape ? 15 : 14, subSize: 13,
            onPress: () => { this.handleAction('toggle_esp'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'G-SAFE', subtitle: this.isLandscape ? '保护' : '',
            active: this.frame.vehicle.ifcs.gSafe,
            ledMode: this.frame.vehicle.ifcs.gSafe ? 'on' : 'off',
            accent: '#2DC4E4', titleSize: this.isLandscape ? 15 : 14, subSize: 13,
            onPress: () => { this.handleAction('toggle_g_safe'); }
          }).layoutWeight(1).height('100%')
        }
        .layoutWeight(0.85)
        .width('100%')

        Row({ space: 5 }) {
          CockpitButton({
            title: 'LIM', subtitle: this.isLandscape ? '限速' : '',
            active: this.frame.vehicle.ifcs.speedLimiter,
            ledMode: this.frame.vehicle.ifcs.speedLimiter ? 'on' : 'off',
            accent: '#2DC4E4', titleSize: this.isLandscape ? 15 : 14, subSize: 13,
            onPress: () => { this.handleAction('toggle_speed_limiter'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'PROX', subtitle: this.isLandscape ? '防撞' : '',
            active: this.frame.vehicle.ifcs.proximityAssist,
            ledMode: this.frame.vehicle.ifcs.proximityAssist ? 'on' : 'off',
            accent: '#2DC4E4', titleSize: this.isLandscape ? 15 : 14, subSize: 13,
            onPress: () => { this.handleAction('toggle_proximity'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'READY', subtitle: this.isLandscape ? '起飞准备' : '',
            active: true,
            ledMode: 'on',
            accent: '#DF3E47', titleSize: this.isLandscape ? 14.5 : 13.5, subSize: 13,
            onPress: () => { this.handleAction('flight_ready'); }
          }).layoutWeight(1).height('100%')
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
  PowerPage() {
    Row({ space: 8 }) {
      Column({ space: 6 }) {
        Column() {
          PowerPipsPanel({
            pools: this.frame.powerGrid.pool,
            totalBudget: this.frame.powerGrid.totalBudget,
            usedBudget: this.frame.powerGrid.usedBudget,
            canControl: this.powerGridControl || this.showDebug,
            largeMode: true,
            disabledIds: this.disabledPipIds(),
            onAdjustPip: (poolId: string, delta: number) => {
              this.handleAdjustPip(poolId, delta);
            }
          })
        }.layoutWeight(1).width('100%')

        // Compact live power bus summary strip
        Row({ space: 6 }) {
          Row() {
            Text('ONLINE').fontSize(10).fontColor('#5B8FA6')
            Blank()
            Text(`${this.onlineBreakerCount()}/9`).fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.onlineBreakerCount() === 9 ? '#2DC4E4' : '#E89A2C')
          }.layoutWeight(1).padding({ left: 10, right: 10, top: 8, bottom: 8 }).backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })

          Row() {
            Text('REACTOR').fontSize(10).fontColor('#5B8FA6')
            Blank()
            Text(this.frame.vehicle.powerBool.powerplants ? 'ONLINE' : 'OFFLINE')
              .fontSize(12).fontWeight(FontWeight.Bold)
              .fontColor(this.frame.vehicle.powerBool.powerplants ? '#2DC4E4' : '#DF3E47')
          }.layoutWeight(1).padding({ left: 10, right: 10, top: 8, bottom: 8 }).backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })

          Row() {
            Text('SHLD BUS').fontSize(10).fontColor('#5B8FA6')
            Blank()
            Text((this.frame.vehicle.powerBool.shieldGenerators && this.frame.vehicle.powerBool.shieldEmitters) ? 'LINKED' : 'CUT')
              .fontSize(12).fontWeight(FontWeight.Bold)
              .fontColor((this.frame.vehicle.powerBool.shieldGenerators && this.frame.vehicle.powerBool.shieldEmitters) ? '#2DC4E4' : '#E89A2C')
          }.layoutWeight(1).padding({ left: 10, right: 10, top: 8, bottom: 8 }).backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })
        }.width('100%')
      }.layoutWeight(7).height('100%')

      Column({ space: 6 }) {
        // 4 real controllable V1 power switches (SHLD G + SHLD E merged)
        Column() {
          this.PanelHeader('POWER / 实机电源开关', 'LIVE CTRL')
          Column({ space: 6 }) {
            Row({ space: 6 }) {
              CockpitButton({
                title: 'PWR PLT',
                subtitle: `发电 · ${this.frame.vehicle.powerBool.powerplants ? 'ON' : 'OFF'}`,
                active: this.frame.vehicle.powerBool.powerplants,
                ledMode: this.frame.vehicle.powerBool.powerplants ? 'on' : 'alert',
                flashPhase: this.flashPhase,
                accent: '#2DC4E4',
                titleSize: 17,
                subSize: 13,
                onPress: () => { this.handleTogglePowerBool('powerplants'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'ENG',
                subtitle: `引擎 · ${this.frame.vehicle.powerBool.engines ? 'ON' : 'OFF'}`,
                active: this.frame.vehicle.powerBool.engines,
                ledMode: this.frame.vehicle.powerBool.engines ? 'on' : 'off',
                accent: '#2DC4E4',
                titleSize: 17,
                subSize: 13,
                onPress: () => { this.handleTogglePowerBool('engines'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')

            Row({ space: 6 }) {
              CockpitButton({
                title: 'WPN',
                subtitle: `武器 · ${this.frame.vehicle.powerBool.weapons ? 'ON' : 'OFF'}`,
                active: this.frame.vehicle.powerBool.weapons,
                ledMode: this.frame.vehicle.powerBool.weapons ? 'on' : 'off',
                accent: '#2DC4E4',
                titleSize: 17,
                subSize: 13,
                onPress: () => { this.handleTogglePowerBool('weapons'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'SHLD',
                subtitle: `G:${this.frame.vehicle.powerBool.shieldGenerators ? 'ON' : 'OFF'} · E:${this.frame.vehicle.powerBool.shieldEmitters ? 'ON' : 'OFF'}`,
                active: this.frame.vehicle.powerBool.shieldGenerators || this.frame.vehicle.powerBool.shieldEmitters,
                ledMode: (this.frame.vehicle.powerBool.shieldGenerators && this.frame.vehicle.powerBool.shieldEmitters)
                  ? 'on'
                  : ((this.frame.vehicle.powerBool.shieldGenerators || this.frame.vehicle.powerBool.shieldEmitters) ? 'warn' : 'off'),
                accent: '#2DC4E4',
                titleSize: 17,
                subSize: 13,
                onPress: () => { this.handleTogglePowerBool('shields'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')
          }
          .layoutWeight(1).width('100%').padding(8)
        }
        .layoutWeight(1.45).width('100%')
        .backgroundColor('#060D15')
        .border({ width: 1, color: '#1B4358' })

        // 4 real read-only V1 telemetry status tiles (no write triggers in SC API v1)
        Column() {
          this.PanelHeader('SUBSYSTEMS / 只读状态', 'V1 RO')
          Row({ space: 6 }) {
            ReadOnlyBreakerView({ title: 'COOL', zh: '冷却', isOn: this.frame.vehicle.powerBool.coolers }).layoutWeight(1).height('100%')
            ReadOnlyBreakerView({ title: 'LIFE', zh: '维生', isOn: this.frame.vehicle.powerBool.lifeSupport }).layoutWeight(1).height('100%')
            ReadOnlyBreakerView({ title: 'GRAV', zh: '重力', isOn: this.frame.vehicle.powerBool.gravityGenerators }).layoutWeight(1).height('100%')
            ReadOnlyBreakerView({ title: 'RADR', zh: '雷达', isOn: this.frame.vehicle.powerBool.sensors }).layoutWeight(1).height('100%')
          }
          .layoutWeight(1).width('100%').padding(8)
        }
        .layoutWeight(0.85).width('100%')
        .backgroundColor('#060D15')
        .border({ width: 1, color: '#163245' })

        // 4 verified live single-tap SC actions (no hold required)
        Column() {
          this.PanelHeader('QUICK / 快捷按键', 'SINGLE TAP')
          Row({ space: 6 }) {
            CockpitButton({
              title: 'READY',
              subtitle: '起飞准备',
              active: false,
              ledMode: 'off',
              accent: '#33C784',
              titleSize: 15.5,
              subSize: 13,
              onPress: () => { this.handleAction('flight_ready'); }
            }).layoutWeight(1).height('100%')

            CockpitButton({
              title: 'ATC',
              subtitle: '呼叫塔台',
              active: false,
              ledMode: 'off',
              accent: '#2DC4E4',
              titleSize: 15.5,
              subSize: 13,
              onPress: () => { this.handleAction('atc_request'); }
            }).layoutWeight(1).height('100%')

            CockpitButton({
              title: 'DOCK',
              subtitle: '请求对接',
              active: false,
              ledMode: 'off',
              accent: '#2DC4E4',
              titleSize: 15.5,
              subSize: 13,
              onPress: () => { this.handleAction('docking_request'); }
            }).layoutWeight(1).height('100%')

            CockpitButton({
              title: 'RST G',
              subtitle: '重置G峰',
              active: false,
              ledMode: 'off',
              accent: '#E89A2C',
              titleSize: 15.5,
              subSize: 13,
              onPress: () => { this.handleAction('reset_gmeter'); }
            }).layoutWeight(1).height('100%')
          }
          .layoutWeight(1).width('100%').padding(8)
        }
        .layoutWeight(0.95).width('100%')
        .backgroundColor('#060D15')
        .border({ width: 1, color: '#1B4358' })
      }
      .layoutWeight(5).height('100%')
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  FootPage() {
    Row({ space: 8 }) {
      Column() {
        this.PanelHeader('BIO-VITALS / 体征', 'ACTOR')
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            VitalMetricTile({ label: 'HEALTH 生命', valueText: `${Math.round(this.frame.actor.healthPct)}%`, percent: this.frame.actor.healthPct, accent: '#33C784' }).layoutWeight(1).height('100%')
            VitalMetricTile({ label: 'OXYGEN 氧气', valueText: `${Math.round(this.frame.actor.oxygenPct)}%`, percent: this.frame.actor.oxygenPct, accent: '#2DC4E4' }).layoutWeight(1).height('100%')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            VitalMetricTile({ label: 'HUNGER 饥饿', valueText: `${Math.round(this.frame.actor.hungerPct)}%`, percent: this.frame.actor.hungerPct, accent: '#38AEE8' }).layoutWeight(1).height('100%')
            VitalMetricTile({ label: 'THIRST 口渴', valueText: `${Math.round(this.frame.actor.thirstPct)}%`, percent: this.frame.actor.thirstPct, accent: '#E89A2C' }).layoutWeight(1).height('100%')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            VitalMetricTile({ label: 'TEMP 体温', valueText: `${this.frame.actor.bodyTempC.toFixed(1)}°C`, percent: -1, accent: '#D8F5FC' }).layoutWeight(1).height('100%')
            VitalMetricTile({ label: 'HEART 心率', valueText: `${Math.round(this.frame.actor.heartRateBpm)} BPM`, percent: -1, accent: '#D8F5FC' }).layoutWeight(1).height('100%')
          }.layoutWeight(1).width('100%')
        }.layoutWeight(1).width('100%').padding(8)
      }.layoutWeight(1).height('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })

      Column() {
        this.PanelHeader('ENVIRONMENT / 环境', 'LOCAL')
        Column({ space: 6 }) {
          Column({ space: 3 }) {
            Text('LOCATION HIERARCHY').fontSize(10).fontColor('#5B8FA6')
            Text(this.frame.actor.locationPath.length > 0 ? this.frame.actor.locationPath : '区域未知')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .lineHeight(20)
              .fontColor('#D8F5FC')
              .width('100%')
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`管辖：${this.frame.actor.jurisdiction}`).fontSize(11).fontColor('#7CAFC4').maxLines(1)
          }.width('100%').padding(12).alignItems(HorizontalAlign.Start).backgroundColor('#03080D').border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
          Row({ space: 6 }) {
            VitalMetricTile({ label: 'EXT TEMP', valueText: `${Math.round(this.frame.actor.externalTempC)}°C`, percent: -1, accent: '#E89A2C' }).layoutWeight(1).height('100%')
            VitalMetricTile({ label: 'GRAVITY', valueText: `${this.frame.actor.gravityG.toFixed(2)} G`, percent: -1, accent: '#D8F5FC' }).layoutWeight(1).height('100%')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            VitalMetricTile({ label: 'RADIATION', valueText: `${this.frame.actor.radiationRate.toFixed(2)}`, percent: -1, accent: '#33C784' }).layoutWeight(1).height('100%')
            VitalMetricTile({ label: 'PRESSURE', valueText: `${this.frame.actor.pressureAtm.toFixed(1)} atm`, percent: -1, accent: '#D8F5FC' }).layoutWeight(1).height('100%')
          }.layoutWeight(1).width('100%')
          Row({ space: 6 }) {
            VitalMetricTile({ label: 'CRIMESTAT', valueText: `CS ${this.frame.actor.crimeStat}`, percent: -1, accent: this.frame.actor.crimeStat > 0 ? '#DF3E47' : '#33C784' }).layoutWeight(1).height('100%')
            VitalMetricTile({ label: 'INTOX 中毒', valueText: this.frame.actor.intoxLevel === 0 ? 'SOBER' : `LV ${this.frame.actor.intoxLevel}`, percent: -1, accent: this.frame.actor.intoxLevel === 0 ? '#5CD9A2' : '#E89A2C' }).layoutWeight(1).height('100%')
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
        }.layoutWeight(1).width('100%').padding(10)
      }.layoutWeight(1).height('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  MainPowerQuickCard() {
    Column() {
      this.PanelHeader('POWER & QUICK / 电源与快捷按键', 'LIVE CTRL')
      Column({ space: 5 }) {
        // 4 real controllable V1 power switches
        Row({ space: 5 }) {
          CockpitButton({
            title: 'PWR PLT',
            subtitle: `发电 · ${this.frame.vehicle.powerBool.powerplants ? 'ON' : 'OFF'}`,
            active: this.frame.vehicle.powerBool.powerplants,
            ledMode: this.frame.vehicle.powerBool.powerplants ? 'on' : 'alert',
            flashPhase: this.flashPhase,
            accent: '#2DC4E4',
            titleSize: 15.5,
            subSize: 13,
            onPress: () => { this.handleTogglePowerBool('powerplants'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'ENG',
            subtitle: `引擎 · ${this.frame.vehicle.powerBool.engines ? 'ON' : 'OFF'}`,
            active: this.frame.vehicle.powerBool.engines,
            ledMode: this.frame.vehicle.powerBool.engines ? 'on' : 'off',
            accent: '#2DC4E4',
            titleSize: 15.5,
            subSize: 13,
            onPress: () => { this.handleTogglePowerBool('engines'); }
          }).layoutWeight(1).height('100%')
        }.layoutWeight(1).width('100%')

        Row({ space: 5 }) {
          CockpitButton({
            title: 'WPN',
            subtitle: `武器 · ${this.frame.vehicle.powerBool.weapons ? 'ON' : 'OFF'}`,
            active: this.frame.vehicle.powerBool.weapons,
            ledMode: this.frame.vehicle.powerBool.weapons ? 'on' : 'off',
            accent: '#2DC4E4',
            titleSize: 15.5,
            subSize: 13,
            onPress: () => { this.handleTogglePowerBool('weapons'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'SHLD',
            subtitle: `G:${this.frame.vehicle.powerBool.shieldGenerators ? 'ON' : 'OFF'} · E:${this.frame.vehicle.powerBool.shieldEmitters ? 'ON' : 'OFF'}`,
            active: this.frame.vehicle.powerBool.shieldGenerators || this.frame.vehicle.powerBool.shieldEmitters,
            ledMode: (this.frame.vehicle.powerBool.shieldGenerators && this.frame.vehicle.powerBool.shieldEmitters)
              ? 'on'
              : ((this.frame.vehicle.powerBool.shieldGenerators || this.frame.vehicle.powerBool.shieldEmitters) ? 'warn' : 'off'),
            accent: '#2DC4E4',
            titleSize: 15.5,
            subSize: 13,
            onPress: () => { this.handleTogglePowerBool('shields'); }
          }).layoutWeight(1).height('100%')
        }.layoutWeight(1).width('100%')

        // 4 real single-tap quick actions (CARGO swapped here from ControlsCard)
        Row({ space: 5 }) {
          CockpitButton({
            title: 'CARGO',
            subtitle: '货运区',
            active: false,
            ledMode: 'off',
            accent: '#E89A2C',
            titleSize: 14.5,
            subSize: 13,
            onPress: () => { this.handleAction('atc_loading_area'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'ATC',
            subtitle: '呼叫塔台',
            active: false,
            ledMode: 'off',
            accent: '#2DC4E4',
            titleSize: 14.5,
            subSize: 13,
            onPress: () => { this.handleAction('atc_request'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'DOCK',
            subtitle: '请求对接',
            active: false,
            ledMode: 'off',
            accent: '#2DC4E4',
            titleSize: 14.5,
            subSize: 13,
            onPress: () => { this.handleAction('docking_request'); }
          }).layoutWeight(1).height('100%')

          CockpitButton({
            title: 'RST G',
            subtitle: '重置G峰',
            active: false,
            ledMode: 'off',
            accent: '#E89A2C',
            titleSize: 14.5,
            subSize: 13,
            onPress: () => { this.handleAction('reset_gmeter'); }
          }).layoutWeight(1).height('100%')
        }.layoutWeight(0.95).width('100%')
      }
      .layoutWeight(1).width('100%').padding(7)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }

  @Builder
  WeaponsPage() {
    Row({ space: 8 }) {
      // Left: Weapon preset (RO), individual weapons list, countermeasures & remote turrets
      Column({ space: 6 }) {
        Column() {
          this.PanelHeader('WEAPONS / 武器编组与状态', `${this.frame.weapons.readyCount}/${this.frame.weapons.totalCount} RDY`)
          Column({ space: 5 }) {
            Row({ space: 6 }) {
              Text('ACTIVE PRESET').fontSize(10).fontColor('#5B8FA6')
              Text(this.frame.weapons.presetName).fontSize(15).fontWeight(FontWeight.Bold).fontColor('#E6FAFF').maxLines(1)
              Blank()
              Text('API v1 无编组切换').fontSize(10).fontColor('#7D9FB0')
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .backgroundColor('#03080D')
            .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#2DC4E4' })

            Column({ space: 4 }) {
              if (this.frame.weapons.items.length === 0) {
                Text('暂无武器列表遥测').fontSize(12).fontColor('#5C7685').padding(12)
              } else {
                ForEach(this.frame.weapons.items, (wpn: WeaponUnitItem, _idx: number) => {
                  Row({ space: 6 }) {
                    Row()
                      .width(4)
                      .height(14)
                      .backgroundColor(wpn.readyToFire ? '#33C784' : (wpn.isPowered ? '#E89A2C' : '#3C4D57'))
                    Text(wpn.name)
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(wpn.isPowered ? '#D8F5FC' : '#5F7785')
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(wpn.containedInPreset ? 'GRP' : 'OFF')
                      .fontSize(10)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(wpn.containedInPreset ? '#2DC4E4' : '#4E6573')
                    Text(wpn.readyToFire ? 'RDY' : (wpn.isPowered ? 'WAIT' : 'PWR OFF'))
                      .fontSize(10)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(wpn.readyToFire ? '#5CD9A2' : (wpn.isPowered ? '#F0AD4E' : '#DF3E47'))
                  }
                  .width('100%')
                  .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                  .backgroundColor('#03080D')
                  .border({ width: 1, color: '#143044' })
                }, (wpn: WeaponUnitItem, idx: number) => `${idx}-${wpn.name}-${wpn.isPowered ? 1 : 0}-${wpn.readyToFire ? 1 : 0}-${wpn.containedInPreset ? 1 : 0}`)
              }
            }
            .layoutWeight(1)
            .width('100%')

            Row({ space: 6 }) {
              Row() {
                Text('DECOY 诱饵').fontSize(11.5).fontWeight(FontWeight.Medium).fontColor('#A87A2A')
                Blank()
                Text(`${this.frame.weapons.decoyCount}`).fontSize(22).fontWeight(FontWeight.Bold).fontColor('#E6FAFF')
              }.layoutWeight(1).padding({ left: 10, right: 10, top: 6, bottom: 6 }).backgroundColor('#03080D').border({ width: 1, color: '#143044' }).alignItems(VerticalAlign.Center)

              Row() {
                Text('NOISE 箔条').fontSize(11.5).fontWeight(FontWeight.Medium).fontColor('#5B8FA6')
                Blank()
                Text(`${this.frame.weapons.noiseCount}`).fontSize(22).fontWeight(FontWeight.Bold).fontColor('#E6FAFF')
              }.layoutWeight(1).padding({ left: 10, right: 10, top: 6, bottom: 6 }).backgroundColor('#03080D').border({ width: 1, color: '#143044' }).alignItems(VerticalAlign.Center)
            }.width('100%')
          }
          .layoutWeight(1).width('100%').padding(8)
        }
        .layoutWeight(1.45).width('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })

        // Remote turret seats
        Column() {
          this.PanelHeader('TURRETS / 遥控炮塔', 'SEAT')
          Row({ space: 6 }) {
            CockpitButton({
              title: 'TURRET 1', subtitle: '进入炮塔 1',
              active: false, ledMode: 'off', accent: '#E89A2C',
              titleSize: 15.5, subSize: 13,
              onPress: () => { this.handleAction('enter_turret_1'); }
            }).layoutWeight(1).height('100%')
            CockpitButton({
              title: 'TURRET 2', subtitle: '进入炮塔 2',
              active: false, ledMode: 'off', accent: '#E89A2C',
              titleSize: 15.5, subSize: 13,
              onPress: () => { this.handleAction('enter_turret_2'); }
            }).layoutWeight(1).height('100%')
            CockpitButton({
              title: 'TURRET 3', subtitle: '进入炮塔 3',
              active: false, ledMode: 'off', accent: '#E89A2C',
              titleSize: 15.5, subSize: 13,
              onPress: () => { this.handleAction('enter_turret_3'); }
            }).layoutWeight(1).height('100%')
          }
          .layoutWeight(1).width('100%').padding(8)
        }
        .layoutWeight(0.65).width('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })
      }
      .layoutWeight(4.5).height('100%')

      // Center: Weapon fire/pip switches, Port locks, and IFCS extra toggles
      Column({ space: 6 }) {
        Column() {
          this.PanelHeader('FIRE & PIP / 武器与准星控制', 'LIVE CTRL')
          Column({ space: 6 }) {
            Row({ space: 6 }) {
              CockpitButton({
                title: 'GIMBALS', subtitle: this.frame.weapons.gimbalsLocked ? '已锁定' : '自由追踪',
                active: this.frame.weapons.gimbalsLocked,
                ledMode: this.frame.weapons.gimbalsLocked ? 'warn' : 'on',
                accent: '#2DC4E4', titleSize: 16, subSize: 13,
                onPress: () => { this.handleAction('toggle_gimbals'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'STAGGER', subtitle: this.frame.weapons.staggeredFire ? '交错射击 ON' : '齐射 OFF',
                active: this.frame.weapons.staggeredFire,
                ledMode: this.frame.weapons.staggeredFire ? 'on' : 'off',
                accent: '#2DC4E4', titleSize: 16, subSize: 13,
                onPress: () => { this.handleAction('toggle_staggered'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')

            Row({ space: 6 }) {
              CockpitButton({
                title: 'LEAD / LAG', subtitle: this.frame.weapons.useLagPips ? '后置 LAG' : '前置 LEAD',
                active: this.frame.weapons.useLagPips,
                ledMode: this.frame.weapons.useLagPips ? 'warn' : 'on',
                accent: '#2DC4E4', titleSize: 16, subSize: 13,
                onPress: () => { this.handleAction('toggle_lead_lag'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'PIP GROUP', subtitle: this.frame.weapons.useSinglePips ? '单点合并' : '分组准星',
                active: this.frame.weapons.useSinglePips,
                ledMode: this.frame.weapons.useSinglePips ? 'on' : 'off',
                accent: '#2DC4E4', titleSize: 16, subSize: 13,
                onPress: () => { this.handleAction('toggle_pip_combo'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')

            Row({ space: 6 }) {
              CockpitButton({
                title: 'PIP FADE', subtitle: this.frame.weapons.useFadingPips ? '淡出 ON' : '淡出 OFF',
                active: this.frame.weapons.useFadingPips,
                ledMode: this.frame.weapons.useFadingPips ? 'on' : 'off',
                accent: '#2DC4E4', titleSize: 15, subSize: 13,
                onPress: () => { this.handleAction('toggle_pip_fade'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'PREC LINE', subtitle: this.frame.weapons.precisionLines ? '辅助线 ON' : '辅助线 OFF',
                active: this.frame.weapons.precisionLines,
                ledMode: this.frame.weapons.precisionLines ? 'on' : 'off',
                accent: '#2DC4E4', titleSize: 15, subSize: 13,
                onPress: () => { this.handleAction('toggle_prec_line'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'UI SCALE', subtitle: this.frame.weapons.magnifiedUi ? '放大 ON' : '标准 OFF',
                active: this.frame.weapons.magnifiedUi,
                ledMode: this.frame.weapons.magnifiedUi ? 'on' : 'off',
                accent: '#2DC4E4', titleSize: 15, subSize: 13,
                onPress: () => { this.handleAction('toggle_wpn_ui_scale'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(0.9).width('100%')
          }
          .layoutWeight(1).width('100%').padding(8)
        }
        .layoutWeight(1.3).width('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })

        Column() {
          this.PanelHeader('PORT & IFCS / 挂点锁与飞控辅助', 'ACTION')
          Row({ space: 6 }) {
            CockpitButton({
              title: 'PORT\nLOCK', subtitle: '切换挂点锁',
              active: false, ledMode: 'off', accent: '#E89A2C',
              titleSize: 15, subSize: 13,
              onPress: () => { this.handleAction('toggle_portlocks'); }
            }).layoutWeight(1).height('100%')

            CockpitButton({
              title: 'GRAV C', subtitle: this.frame.vehicle.ifcs.gravityComp ? '重力补偿 ON' : 'OFF',
              active: this.frame.vehicle.ifcs.gravityComp,
              ledMode: this.frame.vehicle.ifcs.gravityComp ? 'on' : 'off',
              accent: '#2DC4E4', titleSize: 15, subSize: 13,
              onPress: () => { this.handleAction('toggle_grav_comp'); }
            }).layoutWeight(1).height('100%')

            CockpitButton({
              title: 'WIND C', subtitle: this.frame.vehicle.ifcs.windComp ? '风力补偿 ON' : 'OFF',
              active: this.frame.vehicle.ifcs.windComp,
              ledMode: this.frame.vehicle.ifcs.windComp ? 'on' : 'off',
              accent: '#2DC4E4', titleSize: 15, subSize: 13,
              onPress: () => { this.handleAction('toggle_wind_comp'); }
            }).layoutWeight(1).height('100%')

            CockpitButton({
              title: 'STAB', subtitle: this.frame.vehicle.ifcs.stability ? '稳定辅助 ON' : 'OFF',
              active: this.frame.vehicle.ifcs.stability,
              ledMode: this.frame.vehicle.ifcs.stability ? 'on' : 'off',
              accent: '#2DC4E4', titleSize: 15, subSize: 13,
              onPress: () => { this.handleAction('toggle_stability'); }
            }).layoutWeight(1).height('100%')
          }
          .layoutWeight(1).width('100%').padding(8)
        }
        .layoutWeight(0.85).width('100%').backgroundColor('#060D15').border({ width: 1, color: '#1B4358' })
      }
      .layoutWeight(5.4).height('100%')
    }
    .layoutWeight(1)
    .width('100%')
  }

  private resolvedWorkTab(): string {
    if (this.workSubTab === 'mining' || this.workSubTab === 'salvage') {
      return this.workSubTab;
    }
    return this.frame.actor.operatorMode === 'SALVAGE' ? 'salvage' : 'mining';
  }

  @Builder
  WorkPage() {
    Row({ space: 6 }) {
      // Left: Industrial orange status, location, mode switches & compact utility grid
      Column({ space: 6 }) {
        Column() {
          Row() {
            Row({ space: 6 }) {
              Row().width(4).height(11).backgroundColor('#FF9429')
              Text('WORK OPS / 工业作业模式')
                .fontSize(11.5).fontWeight(FontWeight.Bold).fontColor('#FFAE57').letterSpacing(1.1)
            }
            Blank()
            Text(this.frame.actor.operatorMode === 'MINING'
              ? 'MINING 采矿'
              : (this.frame.actor.operatorMode === 'SALVAGE' ? 'SALVAGE 打捞' : this.frame.actor.operatorMode))
              .fontSize(10.5).fontWeight(FontWeight.Bold).fontColor('#FF9429')
          }
          .width('100%').padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor('#1A1006').border({ width: { bottom: 1 }, color: '#6E3E10' })

          Column({ space: 5 }) {
            Column({ space: 2 }) {
              Text('CURRENT LOCATION / 当前位置').fontSize(13).fontColor('#B87B3B')
              Text(this.frame.actor.locationPath.length > 0 ? this.frame.actor.locationPath : '区域未知')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .lineHeight(19)
                .fontColor('#FFE5C4')
                .width('100%')
                .maxLines(3)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(`${this.frame.vehicle.name} · HULL ${Math.round(this.frame.vehicle.healthPct)}%`)
                .fontSize(10.5).fontColor('#C99A6B').maxLines(1)
            }
            .width('100%').padding(8).alignItems(HorizontalAlign.Start)
            .backgroundColor('#0F0904').border({ width: { left: 3, top: 1, right: 1, bottom: 1 }, color: '#8C4E12' })

            Row({ space: 5 }) {
              Column({ space: 2 }) {
                Row() {
                  Text('HYD 氢燃').fontSize(10).fontColor('#B87B3B')
                  Blank()
                  Text(`${Math.round(this.frame.vehicle.flight.hydrogenPct)}%`).fontSize(12).fontWeight(FontWeight.Bold).fontColor('#FFD09B')
                }.width('100%')
                SegmentedHudBar({ percent: this.frame.vehicle.flight.hydrogenPct, segments: 10, barColor: '#FF9429', barHeight: 6 })
              }.layoutWeight(1).padding(6).backgroundColor('#0F0904').border({ width: 1, color: '#5A3410' })

              Column({ space: 2 }) {
                Row() {
                  Text('QTF 量子').fontSize(10).fontColor('#B87B3B')
                  Blank()
                  Text(`${Math.round(this.frame.vehicle.flight.quantumPct)}%`).fontSize(12).fontWeight(FontWeight.Bold).fontColor('#FFD09B')
                }.width('100%')
                SegmentedHudBar({ percent: this.frame.vehicle.flight.quantumPct, segments: 10, barColor: '#E89A2C', barHeight: 6 })
              }.layoutWeight(1).padding(6).backgroundColor('#0F0904').border({ width: 1, color: '#5A3410' })
            }.width('100%')

            // Verified mode quick switches
            Row({ space: 5 }) {
              CockpitButton({
                title: 'MINING', subtitle: '采矿',
                active: this.frame.actor.operatorMode === 'MINING',
                ledMode: this.frame.actor.operatorMode === 'MINING' ? 'warn' : 'off',
                accent: '#FF9429', titleSize: 14.5, subSize: 13,
                onPress: () => {
                  this.workSubTab = 'mining';
                  this.handleAction('set_mode_mining');
                }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'SALVAGE', subtitle: '打捞',
                active: this.frame.actor.operatorMode === 'SALVAGE',
                ledMode: this.frame.actor.operatorMode === 'SALVAGE' ? 'warn' : 'off',
                accent: '#FF9429', titleSize: 14.5, subSize: 13,
                onPress: () => {
                  this.workSubTab = 'salvage';
                  this.handleAction('set_mode_salvage');
                }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'SCAN', subtitle: '扫描',
                active: this.frame.actor.operatorMode === 'SCANNING',
                ledMode: this.frame.actor.operatorMode === 'SCANNING' ? 'warn' : 'off',
                accent: '#E89A2C', titleSize: 14.5, subSize: 13,
                onPress: () => { this.handleAction('set_mode_scan'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')
          }
          .layoutWeight(1).width('100%').padding(6)
        }
        .layoutWeight(1.05).width('100%').backgroundColor('#120B05').border({ width: 1, color: '#8C4E12' })

        // Compact 2x3 utility grid
        Column() {
          Row() {
            Row({ space: 6 }) {
              Row().width(4).height(11).backgroundColor('#FF9429')
              Text('UTILITY / 作业辅助')
                .fontSize(11).fontWeight(FontWeight.Bold).fontColor('#FFAE57').letterSpacing(1.0)
            }
            Blank()
            Text('LIVE').fontSize(10).fontWeight(FontWeight.Bold).fontColor('#FFD09B')
          }
          .width('100%').padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor('#1A1006').border({ width: { bottom: 1 }, color: '#6E3E10' })

          Column({ space: 5 }) {
            Row({ space: 5 }) {
              CockpitButton({
                title: 'CARGO', subtitle: '货运区',
                active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14, subSize: 13,
                onPress: () => { this.handleAction('atc_loading_area'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'ATC', subtitle: '塔台',
                active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14, subSize: 13,
                onPress: () => { this.handleAction('atc_request'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'DOCK', subtitle: '对接',
                active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14, subSize: 13,
                onPress: () => { this.handleAction('docking_request'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')

            Row({ space: 5 }) {
              CockpitButton({
                title: 'XFORM', subtitle: this.frame.vehicle.transformState === 'DEPLOYED' ? '展开' : '标准',
                active: this.frame.vehicle.transformState === 'DEPLOYED',
                ledMode: this.frame.vehicle.transformState === 'DEPLOYED' ? 'warn' : 'off',
                accent: '#FF9429', titleSize: 14, subSize: 13,
                onPress: () => { this.handleAction('toggle_transform'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'LIGHTS', subtitle: this.frame.vehicle.lightsOn ? 'ON' : 'OFF',
                active: this.frame.vehicle.lightsOn,
                ledMode: this.frame.vehicle.lightsOn ? 'warn' : 'off',
                accent: '#FF9429', titleSize: 14, subSize: 13,
                onPress: () => { this.handleAction('toggle_lights'); }
              }).layoutWeight(1).height('100%')

              CockpitButton({
                title: 'NV', subtitle: this.frame.vehicle.ifcs.nightVision ? 'ON' : 'OFF',
                active: this.frame.vehicle.ifcs.nightVision,
                ledMode: this.frame.vehicle.ifcs.nightVision ? 'warn' : 'off',
                accent: '#FF9429', titleSize: 14, subSize: 13,
                onPress: () => { this.handleAction('toggle_nv'); }
              }).layoutWeight(1).height('100%')
            }.layoutWeight(1).width('100%')
          }
          .layoutWeight(1).width('100%').padding(6)
        }
        .layoutWeight(0.95).width('100%').backgroundColor('#120B05').border({ width: 1, color: '#8C4E12' })
      }
      .layoutWeight(3.8).height('100%')

      // Right: Full verified Mining (6) & Salvage (16) control matrix with live tab switch
      Column({ space: 6 }) {
        Row({ space: 6 }) {
          Button('MINING / 采矿控制 (6)')
            .layoutWeight(1).height(32).fontSize(12).fontWeight(FontWeight.Bold).borderRadius(0)
            .fontColor(this.resolvedWorkTab() === 'mining' ? '#FFE5C4' : '#A87849')
            .backgroundColor(this.resolvedWorkTab() === 'mining' ? '#3B220B' : '#120B05')
            .border({ width: { top: this.resolvedWorkTab() === 'mining' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.resolvedWorkTab() === 'mining' ? '#FF9429' : '#5A3410' })
            .onClick(() => { triggerHapticTick(14); this.workSubTab = 'mining'; })

          Button('SALVAGE / 打捞控制 (16)')
            .layoutWeight(1).height(32).fontSize(12).fontWeight(FontWeight.Bold).borderRadius(0)
            .fontColor(this.resolvedWorkTab() === 'salvage' ? '#FFE5C4' : '#A87849')
            .backgroundColor(this.resolvedWorkTab() === 'salvage' ? '#3B220B' : '#120B05')
            .border({ width: { top: this.resolvedWorkTab() === 'salvage' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.resolvedWorkTab() === 'salvage' ? '#FF9429' : '#5A3410' })
            .onClick(() => { triggerHapticTick(14); this.workSubTab = 'salvage'; })
        }.width('100%')

        if (this.resolvedWorkTab() === 'mining') {
          Column() {
            Row() {
              Row({ space: 6 }) {
                Row().width(4).height(11).backgroundColor('#FF9429')
                Text('MINING OPS / 采矿激光与模组')
                  .fontSize(11.5).fontWeight(FontWeight.Bold).fontColor('#FFAE57').letterSpacing(1.1)
              }
              Blank()
              Text('VERIFIED · 6 ACTIONS').fontSize(10).fontWeight(FontWeight.Bold).fontColor('#FFD09B')
            }
            .width('100%').padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor('#1A1006').border({ width: { bottom: 1 }, color: '#6E3E10' })

            Column({ space: 6 }) {
              Row({ space: 6 }) {
                CockpitButton({
                  title: 'LASER MODE', subtitle: '切换碎裂 / 收集',
                  active: true, ledMode: 'warn', accent: '#FF9429', titleSize: 17, subSize: 13,
                  onPress: () => { this.handleAction('mining_laser_type'); }
                }).layoutWeight(1.25).height('100%')

                CockpitButton({
                  title: 'JETTISON', subtitle: '抛弃易爆货物',
                  active: true, ledMode: 'on', accent: '#DF3E47', titleSize: 17, subSize: 13,
                  onPress: () => { this.handleAction('mining_jettison_volatile'); }
                }).layoutWeight(1).height('100%')
              }.layoutWeight(1.1).width('100%')

              Row({ space: 6 }) {
                CockpitButton({
                  title: 'MOD 1', subtitle: '消耗品 1',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 16.5, subSize: 13,
                  onPress: () => { this.handleAction('mining_consumable_1'); }
                }).layoutWeight(1).height('100%')

                CockpitButton({
                  title: 'MOD 2', subtitle: '消耗品 2',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 16.5, subSize: 13,
                  onPress: () => { this.handleAction('mining_consumable_2'); }
                }).layoutWeight(1).height('100%')

                CockpitButton({
                  title: 'MOD 3', subtitle: '消耗品 3',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 16.5, subSize: 13,
                  onPress: () => { this.handleAction('mining_consumable_3'); }
                }).layoutWeight(1).height('100%')
              }.layoutWeight(1).width('100%')

              Row({ space: 6 }) {
                CockpitButton({
                  title: 'PERM\nMOD', subtitle: '永久模组',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 15, subSize: 13,
                  onPress: () => { this.handleAction('mining_perm_modifier'); }
                }).layoutWeight(1).height('100%')

                CockpitButton({
                  title: 'PING', subtitle: '雷达脉冲',
                  active: true, ledMode: 'warn', accent: '#FF9429', titleSize: 15.5, subSize: 13,
                  onPress: () => { this.handleAction('v_invoke_ping', 0); }
                }).layoutWeight(1).height('100%')

                CockpitButton({
                  title: 'PORT\nLOCK', subtitle: '切换挂点锁',
                  active: false, ledMode: 'off', accent: '#E89A2C', titleSize: 15, subSize: 13,
                  onPress: () => { this.handleAction('toggle_portlocks'); }
                }).layoutWeight(1).height('100%')

                CockpitButton({
                  title: 'ADV\nHUD', subtitle: this.frame.vehicle.ifcs.advancedHudScm ? 'ON' : 'OFF',
                  active: this.frame.vehicle.ifcs.advancedHudScm,
                  ledMode: this.frame.vehicle.ifcs.advancedHudScm ? 'warn' : 'off',
                  accent: '#FF9429', titleSize: 15, subSize: 13,
                  onPress: () => { this.handleAction('toggle_advanced_hud'); }
                }).layoutWeight(1).height('100%')
              }.layoutWeight(0.95).width('100%')
            }
            .layoutWeight(1).width('100%').padding(8)
          }
          .layoutWeight(1).width('100%').backgroundColor('#120B05').border({ width: 1, color: '#8C4E12' })
        } else {
          Column() {
            Row() {
              Row({ space: 6 }) {
                Row().width(4).height(11).backgroundColor('#FF9429')
                Text('SALVAGE OPS / 打捞光束·结构解体·牵引')
                  .fontSize(11.5).fontWeight(FontWeight.Bold).fontColor('#FFAE57').letterSpacing(1.1)
              }
              Blank()
              Text('VERIFIED · 16 ACTIONS').fontSize(10).fontWeight(FontWeight.Bold).fontColor('#FFD09B')
            }
            .width('100%').padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor('#1A1006').border({ width: { bottom: 1 }, color: '#6E3E10' })

            // Exact 4x4 grid for all 16 verified spaceship_salvage actions
            Column({ space: 5 }) {
              Row({ space: 5 }) {
                CockpitButton({
                  title: 'GIMBAL', subtitle: '切换万向节',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_gimbal_mode'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'RST GMB', subtitle: '重置万向节',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_gimbal_reset'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'SPACE −', subtitle: '减小间距',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_spacing_dec'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'SPACE +', subtitle: '增大间距',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_spacing_inc'); }
                }).layoutWeight(1).height('100%')
              }.layoutWeight(1).width('100%')

              Row({ space: 5 }) {
                CockpitButton({
                  title: 'AXIS', subtitle: '切换间距轴',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_spacing_axis'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'ALL HEAD', subtitle: '聚焦全头',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14, subSize: 13,
                  onPress: () => { this.handleAction('salvage_focus_all'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'HEAD L', subtitle: '聚焦左头',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_focus_left'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'HEAD R', subtitle: '聚焦右头',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_focus_right'); }
                }).layoutWeight(1).height('100%')
              }.layoutWeight(1).width('100%')

              Row({ space: 5 }) {
                CockpitButton({
                  title: 'FRACTURE', subtitle: '聚焦碎裂',
                  active: false, ledMode: 'off', accent: '#E89A2C', titleSize: 14, subSize: 13,
                  onPress: () => { this.handleAction('salvage_focus_fracture'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'DISINT', subtitle: '聚焦解体',
                  active: false, ledMode: 'off', accent: '#DF3E47', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_focus_disintegrate'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'TRCT −', subtitle: '牵引拉近',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_tractor_dec'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'TRCT +', subtitle: '牵引拉远',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_tractor_inc'); }
                }).layoutWeight(1).height('100%')
              }.layoutWeight(1).width('100%')

              Row({ space: 5 }) {
                CockpitButton({
                  title: 'MOD FOC', subtitle: '模组·聚焦',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14, subSize: 13,
                  onPress: () => { this.handleAction('salvage_mod_focused'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'MOD L', subtitle: '模组·左',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_mod_left'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'MOD R', subtitle: '模组·右',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14.5, subSize: 13,
                  onPress: () => { this.handleAction('salvage_mod_right'); }
                }).layoutWeight(1).height('100%')
                CockpitButton({
                  title: 'MOD STR', subtitle: '模组·结构',
                  active: false, ledMode: 'off', accent: '#FF9429', titleSize: 14, subSize: 13,
                  onPress: () => { this.handleAction('salvage_mod_structural'); }
                }).layoutWeight(1).height('100%')
              }.layoutWeight(1).width('100%')
            }
            .layoutWeight(1).width('100%').padding(6)
          }
          .layoutWeight(1).width('100%').backgroundColor('#120B05').border({ width: 1, color: '#8C4E12' })
        }
      }
      .layoutWeight(6.2).height('100%')
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  BottomNavBar() {
    Row({ space: 5 }) {
      Button('// MFD')
        .layoutWeight(1).height(34).fontSize(12).fontWeight(FontWeight.Bold).borderRadius(0)
        .fontColor(this.activePage === 'mfd' ? '#E2F8FD' : '#779BAE')
        .backgroundColor(this.activePage === 'mfd' ? '#103447' : '#060D15')
        .border({ width: { top: this.activePage === 'mfd' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'mfd' ? '#2DC4E4' : '#1A3B4E' })
        .onClick(() => { triggerHapticTick(14); this.activePage = 'mfd'; })

      Button('// 武器·炮塔')
        .layoutWeight(1).height(34).fontSize(11.5).fontWeight(FontWeight.Bold).borderRadius(0)
        .fontColor(this.activePage === 'weapons' ? '#E2F8FD' : '#779BAE')
        .backgroundColor(this.activePage === 'weapons' ? '#103447' : '#060D15')
        .border({ width: { top: this.activePage === 'weapons' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'weapons' ? '#2DC4E4' : '#1A3B4E' })
        .onClick(() => { triggerHapticTick(14); this.activePage = 'weapons'; })

      Button('// 电力')
        .layoutWeight(1).height(34).fontSize(12).fontWeight(FontWeight.Bold).borderRadius(0)
        .fontColor(this.activePage === 'power' ? '#E2F8FD' : '#779BAE')
        .backgroundColor(this.activePage === 'power' ? '#103447' : '#060D15')
        .border({ width: { top: this.activePage === 'power' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'power' ? '#2DC4E4' : '#1A3B4E' })
        .onClick(() => { triggerHapticTick(14); this.activePage = 'power'; })

      Button('// 工作')
        .layoutWeight(1).height(34).fontSize(12).fontWeight(FontWeight.Bold).borderRadius(0)
        .fontColor(this.activePage === 'work' ? '#FFE5C4' : '#B58555')
        .backgroundColor(this.activePage === 'work' ? '#3B220B' : '#120B05')
        .border({ width: { top: this.activePage === 'work' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'work' ? '#FF9429' : '#5A3410' })
        .onClick(() => { triggerHapticTick(14); this.activePage = 'work'; })

      Button('// 徒步')
        .layoutWeight(1).height(34).fontSize(12).fontWeight(FontWeight.Bold).borderRadius(0)
        .fontColor(this.activePage === 'foot' ? '#E2F8FD' : '#779BAE')
        .backgroundColor(this.activePage === 'foot' ? '#103447' : '#060D15')
        .border({ width: { top: this.activePage === 'foot' ? 2.5 : 1, left: 1, right: 1, bottom: 1 }, color: this.activePage === 'foot' ? '#2DC4E4' : '#1A3B4E' })
        .onClick(() => { triggerHapticTick(14); this.activePage = 'foot'; })
    }
    .width('100%')
  }

  build() {
    Stack() {
      Column({ space: 6 }) {
        this.TopHeader()

      if (this.activePage !== 'foot') {
        Row() {
          OperatorModeDial({
            currentMode: this.frame.actor.operatorMode,
            compact: !this.isLandscape || this.isSmallWindow,
            onSelectMode: (actionId: string) => {
              this.handleAction(actionId);
            }
          })
        }
        .width('100%')
        .height(this.isLandscape ? 28 : 26)
      }

      if (this.activePage === 'weapons') {
        this.WeaponsPage()
      } else if (this.activePage === 'power') {
        this.PowerPage()
      } else if (this.activePage === 'work') {
        this.WorkPage()
      } else if (this.activePage === 'foot') {
        this.FootPage()
      } else if (this.isLandscape) {
        // 3420x2160 & 2160x1574: 3-column battle deck + slim limiter wheel on far right
        Row({ space: 6 }) {
          Column({ space: 6 }) {
            Column() { this.FlightCard() }.layoutWeight(1.05).width('100%')
            Column() { this.QuantumCard() }.layoutWeight(0.59).width('100%')
            Column() { this.MissionCard() }.layoutWeight(0.36).width('100%')
          }.layoutWeight(1.08).height('100%')

          Column({ space: 6 }) {
            Column() { this.DefenseCard() }.layoutWeight(1.00).width('100%')
            Column() { this.MainPowerQuickCard() }.layoutWeight(1.00).width('100%')
          }.layoutWeight(1.02).height('100%')

          Column() { this.ControlsCard() }.layoutWeight(0.84).height('100%')

          // Far-right slim continuous virtual speed limiter drum roller (no speed readout)
          Column() {
            SpeedLimiterWheel({
              limiterActive: this.frame.vehicle.ifcs.speedLimiter,
              accent: '#2DC4E4',
              slim: true,
              onStep: (direction: string, holdMs: number) => {
                this.handleAction(direction === 'up' ? 'speed_limiter_up' : 'speed_limiter_down', holdMs);
              }
            })
          }
          .width(68)
          .height('100%')
          .padding(4)
          .backgroundColor('#060D15')
          .border({ width: 1, color: '#1B4358' })
        }
        .layoutWeight(1)
        .width('100%')
      } else {
        // 2160x3420 portrait: 4-tier vertical stack with mission card directly beneath QDRV
        Column({ space: 6 }) {
          Column() { this.FlightCard() }.layoutWeight(1.08).width('100%')
          Row({ space: 6 }) {
            Column({ space: 6 }) {
              Column() { this.QuantumCard() }.layoutWeight(0.61).width('100%')
              Column() { this.MissionCard() }.layoutWeight(0.39).width('100%')
            }.layoutWeight(0.95).height('100%')
            Column() { this.DefenseCard() }.layoutWeight(1.05).height('100%')
          }.layoutWeight(0.96).width('100%')
          Column() { this.MainPowerQuickCard() }.layoutWeight(0.84).width('100%')
          Row({ space: 6 }) {
            Column() { this.ControlsCard() }.layoutWeight(1).height('100%')
            Column() {
              SpeedLimiterWheel({
                limiterActive: this.frame.vehicle.ifcs.speedLimiter,
                accent: '#2DC4E4',
                slim: true,
                onStep: (direction: string, holdMs: number) => {
                  this.handleAction(direction === 'up' ? 'speed_limiter_up' : 'speed_limiter_down', holdMs);
                }
              })
            }
            .width(66)
            .height('100%')
            .padding(4)
            .backgroundColor('#060D15')
            .border({ width: 1, color: '#1B4358' })
          }.layoutWeight(1.12).width('100%')
        }
        .layoutWeight(1)
        .width('100%')
      }

      this.BottomNavBar()
      }
      .width('100%')
      .height('100%')
      .padding({
        top: Math.max(8, this.safeTopVp),
        bottom: Math.max(8, this.safeBottomVp),
        left: 8,
        right: 8
      })
      .backgroundColor('#03060A')
      .translate({ x: this.shiftX, y: this.shiftY })
      .onAreaChange((_oldVal: Area, newVal: Area) => {
        const w: number = Number(newVal.width);
        const h: number = Number(newVal.height);
        this.isLandscape = w >= h;
        const smallNow: boolean = w < 1040 || h < 640;
        this.isSmallWindow = smallNow;
        if (!this.speedModeManuallySet) {
          this.speedBigOnly = smallNow;
        }
      })

      if (this.showPrivacyModal) {
        PrivacyModalView({
          firstLaunch: this.privacyIsFirstLaunch,
          appVersion: '0.3.0',
          onAccept: () => {
            this.acceptPrivacyPolicy();
          },
          onDecline: () => {
            this.declinePrivacyAndExit();
          },
          onClose: () => {
            this.showPrivacyModal = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#03060A')
  }
}
