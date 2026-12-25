export interface Capabilities {
  writeActions: boolean;
  directPipControl: boolean;
  armorTelemetry: boolean;
}

export interface ActionItem {
  id: string;
  label: string;
  group: string;
  enabled: boolean;
}

export interface ShipInfo {
  name: string;
  manufacturer: string;
  callsign: string;
}

export interface FlightInfo {
  speedMps: number;
  scmMps: number;
  altitudeM: number;
  hydrogenPct: number;
  quantumPct: number;
  qtActive: boolean;
  qtCountdownSec: number;
  landingGearDown: boolean;
  lightsOn: boolean;
  coupled: boolean;
  masterMode: string;
}

export interface DefenseInfo {
  shieldPct: number;
  shieldRegenPctPerSec: number;
  shieldState: string;
  armorPct: number;
  hullPct: number;
}

export interface PipPoolItem {
  id: string;
  label: string;
  current: number;
  baseRequired: number;
  max: number;
  tempPct: number;
  healthPct: number;
  powered: boolean;
}

export interface PowerInfo {
  totalBudget: number;
  usedBudget: number;
  pool: PipPoolItem[];
}

export interface EngineeringInfo {
  fusesOk: number;
  fusesTotal: number;
  coolantTempPct: number;
  powerDrawPct: number;
  alerts: string[];
}

export interface VitalsInfo {
  healthPct: number;
  oxygenPct: number;
  crimeStat: number;
}

export interface TelemetryFrame {
  type: string;
  ts: number;
  mode: string;
  ship: ShipInfo;
  flight: FlightInfo;
  defense: DefenseInfo;
  power: PowerInfo;
  engineering: EngineeringInfo;
  vitals: VitalsInfo;
}

export interface HelloMessage {
  type: string;
  ts: number;
  protocolVersion: string;
  source: string;
  bridgeVersion: string;
  streamHz: number;
  capabilities: Capabilities;
  actions: ActionItem[];
}

export interface ActionResultMessage {
  type: string;
  ts: number;
  reqId: string;
  actionId: string;
  ok: boolean;
  message: string;
}

export interface BaseMessage {
  type: string;
}

export const DEBUG_MODES: string[] = [
  'FLIGHT',
  'ENGINEERING',
  'MINING',
  'SALVAGE',
  'SCANNING',
  'ON_FOOT'
];

export function createPlaceholderFrame(): TelemetryFrame {
  return {
    type: 'telemetry',
    ts: 0,
    mode: 'FLIGHT',
    ship: {
      name: 'OFFLINE DEMO',
      manufacturer: 'SC',
      callsign: 'STANDBY'
    },
    flight: {
      speedMps: 0,
      scmMps: 230,
      altitudeM: 0,
      hydrogenPct: 0,
      quantumPct: 0,
      qtActive: false,
      qtCountdownSec: 0,
      landingGearDown: false,
      lightsOn: false,
      coupled: true,
      masterMode: 'SCM'
    },
    defense: {
      shieldPct: 0,
      shieldRegenPctPerSec: 0,
      shieldState: 'OFFLINE',
      armorPct: 0,
      hullPct: 0
    },
    power: {
      totalBudget: 14,
      usedBudget: 0,
      pool: [
        { id: 'weapons', label: '武器', current: 0, baseRequired: 1, max: 4, tempPct: 0, healthPct: 100, powered: false },
        { id: 'shields', label: '护盾', current: 0, baseRequired: 2, max: 6, tempPct: 0, healthPct: 100, powered: false },
        { id: 'thrusters', label: '推进', current: 0, baseRequired: 1, max: 4, tempPct: 0, healthPct: 100, powered: false }
      ]
    },
    engineering: {
      fusesOk: 0,
      fusesTotal: 3,
      coolantTempPct: 0,
      powerDrawPct: 0,
      alerts: []
    },
    vitals: {
      healthPct: 100,
      oxygenPct: 100,
      crimeStat: 0
    }
  };
}

export function createDebugShipFrame(presetIndex: number): TelemetryFrame {
  const idx: number = ((presetIndex % 3) + 3) % 3;
  if (idx === 1) {
    return {
      type: 'telemetry',
      ts: Date.now(),
      mode: 'FLIGHT',
      ship: { name: 'Drake Cutlass Black', manufacturer: 'DRAK', callsign: 'OUT-219' },
      flight: {
        speedMps: 168, scmMps: 195, altitudeM: 940, hydrogenPct: 79, quantumPct: 64,
        qtActive: false, qtCountdownSec: 0, landingGearDown: false, lightsOn: true,
        coupled: true, masterMode: 'SCM'
      },
      defense: { shieldPct: 88.5, shieldRegenPctPerSec: 5.2, shieldState: 'CHARGING', armorPct: 92.0, hullPct: 100 },
      power: {
        totalBudget: 18,
        usedBudget: 16,
        pool: [
          { id: 'weapons', label: '武器', current: 3, baseRequired: 1, max: 5, tempPct: 35, healthPct: 100, powered: true },
          { id: 'shields', label: '护盾', current: 4, baseRequired: 2, max: 5, tempPct: 48, healthPct: 96, powered: true },
          { id: 'thrusters', label: '推进', current: 3, baseRequired: 1, max: 5, tempPct: 41, healthPct: 98, powered: true },
          { id: 'coolers', label: '冷却器', current: 2, baseRequired: 1, max: 4, tempPct: 31, healthPct: 100, powered: true },
          { id: 'radar', label: '雷达', current: 1, baseRequired: 1, max: 2, tempPct: 27, healthPct: 100, powered: true },
          { id: 'life_support', label: '生命维持', current: 2, baseRequired: 1, max: 3, tempPct: 25, healthPct: 100, powered: true },
          { id: 'quantum', label: '量子引擎', current: 1, baseRequired: 1, max: 4, tempPct: 24, healthPct: 100, powered: true }
        ]
      },
      engineering: { fusesOk: 4, fusesTotal: 4, coolantTempPct: 33, powerDrawPct: 88.9, alerts: [] },
      vitals: { healthPct: 100, oxygenPct: 98, crimeStat: 0 }
    };
  }
  if (idx === 2) {
    return {
      type: 'telemetry',
      ts: Date.now(),
      mode: 'ENGINEERING',
      ship: { name: 'RSI Polaris', manufacturer: 'RSI', callsign: 'CAP-007' },
      flight: {
        speedMps: 112, scmMps: 152, altitudeM: 4200, hydrogenPct: 91, quantumPct: 84,
        qtActive: false, qtCountdownSec: 0, landingGearDown: false, lightsOn: true,
        coupled: true, masterMode: 'SCM'
      },
      defense: { shieldPct: 96.2, shieldRegenPctPerSec: 10.9, shieldState: 'ONLINE', armorPct: 98.4, hullPct: 100 },
      power: {
        totalBudget: 32,
        usedBudget: 30,
        pool: [
          { id: 'weapons', label: '武器', current: 6, baseRequired: 2, max: 10, tempPct: 44, healthPct: 100, powered: true },
          { id: 'shields', label: '护盾', current: 8, baseRequired: 3, max: 12, tempPct: 56, healthPct: 99, powered: true },
          { id: 'thrusters', label: '推进', current: 5, baseRequired: 2, max: 8, tempPct: 46, healthPct: 100, powered: true },
          { id: 'coolers', label: '冷却器', current: 4, baseRequired: 2, max: 6, tempPct: 34, healthPct: 100, powered: true },
          { id: 'radar', label: '雷达', current: 2, baseRequired: 1, max: 4, tempPct: 28, healthPct: 100, powered: true },
          { id: 'life_support', label: '生命维持', current: 2, baseRequired: 1, max: 4, tempPct: 26, healthPct: 100, powered: true },
          { id: 'quantum', label: '量子引擎', current: 2, baseRequired: 1, max: 6, tempPct: 24, healthPct: 100, powered: true },
          { id: 'gravity', label: '重力发生器', current: 1, baseRequired: 1, max: 3, tempPct: 22, healthPct: 100, powered: true }
        ]
      },
      engineering: { fusesOk: 8, fusesTotal: 8, coolantTempPct: 35, powerDrawPct: 93.8, alerts: [] },
      vitals: { healthPct: 100, oxygenPct: 99, crimeStat: 0 }
    };
  }
  return {
    type: 'telemetry',
    ts: Date.now(),
    mode: 'FLIGHT',
    ship: { name: 'Aegis Sabre', manufacturer: 'AEGS', callsign: 'UEE-042' },
    flight: {
      speedMps: 204, scmMps: 230, altitudeM: 1480, hydrogenPct: 86, quantumPct: 73,
      qtActive: false, qtCountdownSec: 0, landingGearDown: false, lightsOn: true,
      coupled: true, masterMode: 'SCM'
    },
    defense: { shieldPct: 92.0, shieldRegenPctPerSec: 5.2, shieldState: 'ONLINE', armorPct: 96.5, hullPct: 100 },
    power: {
      totalBudget: 14,
      usedBudget: 14,
      pool: [
        { id: 'weapons', label: '武器', current: 3, baseRequired: 1, max: 4, tempPct: 38, healthPct: 100, powered: true },
        { id: 'shields', label: '护盾', current: 4, baseRequired: 2, max: 6, tempPct: 45, healthPct: 99, powered: true },
        { id: 'thrusters', label: '推进', current: 3, baseRequired: 1, max: 4, tempPct: 42, healthPct: 100, powered: true },
        { id: 'coolers', label: '冷却器', current: 2, baseRequired: 1, max: 3, tempPct: 29, healthPct: 100, powered: true },
        { id: 'radar', label: '雷达', current: 1, baseRequired: 1, max: 2, tempPct: 26, healthPct: 100, powered: true },
        { id: 'quantum', label: '量子引擎', current: 1, baseRequired: 1, max: 3, tempPct: 24, healthPct: 100, powered: true }
      ]
    },
    engineering: { fusesOk: 3, fusesTotal: 3, coolantTempPct: 34, powerDrawPct: 100, alerts: [] },
    vitals: { healthPct: 100, oxygenPct: 98, crimeStat: 0 }
  };
}
