export interface Capabilities {
  writeActions: boolean;
  holdableActions: boolean;
  powerBoolState: boolean;
  powerGridControl: boolean;
}

export interface ActionItem {
  id: string;
  label: string;
  category: string;
  holdable: boolean;
  enabled: boolean;
}

export interface Annunciators {
  pwr: string;
  wpn: string;
  thr: string;
  shld: string;
  cool: string;
  qdrv: string;
  radr: string;
  prox: string;
  hit: string;
  misl: string;
}

export interface FlightInfo {
  speedMps: number;
  scmMps: number;
  altitudeM: number;
  radarAltitudeM: number;
  vsiMps: number;
  headingDeg: number;
  gCurrent: number;
  gPeak: number;
  atmosphericDensity: number;
  hydrogenPct: number;
  quantumPct: number;
  boostEngaged: boolean;
  boostOutputPct: number;
  boostReservesPct: number;
  boostCritical: boolean;
}

export interface IfcsSettings {
  coupled: boolean;
  esp: boolean;
  gSafe: boolean;
  cruise: boolean;
  speedLimiter: boolean;
  proximityAssist: boolean;
  nightVision: boolean;
  advancedHudScm: boolean;
  advancedHudNav: boolean;
  gravityComp: boolean;
  windComp: boolean;
  stability: boolean;
}

export interface QuantumInfo {
  state: string;
  spoolPct: number;
  calibrationPct: number;
  destination: string;
  etaSec: number;
  remainingDistanceM: number;
}

export interface ShieldsInfo {
  levelPct: number;
  facesPct: number[];
}

export interface PowerBoolState {
  powerplants: boolean;
  engines: boolean;
  weapons: boolean;
  coolers: boolean;
  lifeSupport: boolean;
  gravityGenerators: boolean;
  sensors: boolean;
  shieldGenerators: boolean;
  shieldEmitters: boolean;
}

export interface VehicleInfo {
  name: string;
  manufacturer: string;
  healthPct: number;
  lightsOn: boolean;
  doorsOpen: boolean;
  doorsLocked: boolean;
  masterMode: string;
  masterModeSpooled: boolean;
  gearState: string;
  vtolState: string;
  transformState: string;
  isLanded: boolean;
  flight: FlightInfo;
  ifcs: IfcsSettings;
  quantum: QuantumInfo;
  shields: ShieldsInfo;
  powerBool: PowerBoolState;
}

export interface WeaponUnitItem {
  name: string;
  isPowered: boolean;
  readyToFire: boolean;
  containedInPreset: boolean;
}

export interface WeaponsInfo {
  presetName: string;
  readyCount: number;
  totalCount: number;
  gimbalsLocked: boolean;
  staggeredFire: boolean;
  useLagPips: boolean;
  useSinglePips: boolean;
  useFadingPips: boolean;
  precisionLines: boolean;
  magnifiedUi: boolean;
  decoyCount: number;
  noiseCount: number;
  items: WeaponUnitItem[];
}

export interface PipPoolItem {
  id: string;
  label: string;
  short: string;
  current: number;
  baseRequired: number;
  max: number;
  powered: boolean;
}

export interface PowerGridInfo {
  totalBudget: number;
  usedBudget: number;
  pool: PipPoolItem[];
}

export interface ActorInfo {
  playerName: string;
  locomotion: string;
  crewRole: string;
  operatorMode: string;
  healthPct: number;
  oxygenPct: number;
  hungerPct: number;
  thirstPct: number;
  bodyTempC: number;
  heartRateBpm: number;
  gravityG: number;
  pressureAtm: number;
  intoxLevel: number;
  externalTempC: number;
  radiationRate: number;
  breathable: boolean;
  locationPath: string;
  jurisdiction: string;
  armisticeZone: boolean;
  crimeStat: number;
  uecBalance: number;
  contractTitle: string;
  contractObjective: string;
  contractCompleted: number;
  contractTotal: number;
  contractEtaSec: number;
}

export interface TelemetryFrame {
  type: string;
  ts: number;
  annunciators: Annunciators;
  vehicle: VehicleInfo;
  weapons: WeaponsInfo;
  powerGrid: PowerGridInfo;
  actor: ActorInfo;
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

export function createDefaultFrame(): TelemetryFrame {
  return {
    type: 'telemetry',
    ts: 0,
    annunciators: {
      pwr: 'NOMINAL',
      wpn: 'NOMINAL',
      thr: 'NOMINAL',
      shld: 'NOMINAL',
      cool: 'NOMINAL',
      qdrv: 'NOMINAL',
      radr: 'NOMINAL',
      prox: 'OFF',
      hit: 'OFF',
      misl: 'OFF'
    },
    vehicle: {
      name: 'SABRE MK II',
      manufacturer: 'AEGS',
      healthPct: 96,
      lightsOn: true,
      doorsOpen: false,
      doorsLocked: true,
      masterMode: 'SCM',
      masterModeSpooled: true,
      gearState: 'RETRACTED',
      vtolState: 'RETRACTED',
      transformState: 'RETRACTED',
      isLanded: false,
      flight: {
        speedMps: 214,
        scmMps: 230,
        altitudeM: 1842,
        radarAltitudeM: 412,
        vsiMps: 12.4,
        headingDeg: 247,
        gCurrent: 2.1,
        gPeak: 5.8,
        atmosphericDensity: 0.84,
        hydrogenPct: 82,
        quantumPct: 67,
        boostEngaged: false,
        boostOutputPct: 0,
        boostReservesPct: 58,
        boostCritical: false
      },
      ifcs: {
        coupled: true,
        esp: true,
        gSafe: true,
        cruise: false,
        speedLimiter: true,
        proximityAssist: true,
        nightVision: false,
        advancedHudScm: true,
        advancedHudNav: true,
        gravityComp: true,
        windComp: true,
        stability: true
      },
      quantum: {
        state: 'ALIGNING',
        spoolPct: 78,
        calibrationPct: 64,
        destination: 'DAYMAR · OM-4',
        etaSec: 18,
        remainingDistanceM: 12600000000
      },
      shields: {
        levelPct: 88,
        facesPct: [94, 89, 78, 92]
      },
      powerBool: {
        powerplants: true,
        engines: true,
        weapons: true,
        coolers: true,
        lifeSupport: true,
        gravityGenerators: true,
        sensors: true,
        shieldGenerators: true,
        shieldEmitters: true
      }
    },
    weapons: {
      presetName: 'ALL WPN',
      readyCount: 4,
      totalCount: 4,
      gimbalsLocked: true,
      staggeredFire: false,
      useLagPips: false,
      useSinglePips: false,
      useFadingPips: false,
      precisionLines: false,
      magnifiedUi: false,
      decoyCount: 48,
      noiseCount: 5,
      items: [
        { name: 'CF-337 Panther #1', isPowered: true, readyToFire: true, containedInPreset: true },
        { name: 'CF-337 Panther #2', isPowered: true, readyToFire: true, containedInPreset: true },
        { name: 'NN-14 Neutron #1', isPowered: true, readyToFire: true, containedInPreset: true },
        { name: 'NN-14 Neutron #2', isPowered: true, readyToFire: true, containedInPreset: true }
      ]
    },
    powerGrid: {
      totalBudget: 16,
      usedBudget: 14,
      pool: [
        { id: 'weapons', label: '武器', short: 'WPN', current: 3, baseRequired: 1, max: 5, powered: true },
        { id: 'shields', label: '护盾', short: 'SHLD', current: 4, baseRequired: 2, max: 6, powered: true },
        { id: 'thrusters', label: '推进', short: 'THR', current: 3, baseRequired: 1, max: 5, powered: true },
        { id: 'coolers', label: '冷却', short: 'COOL', current: 2, baseRequired: 1, max: 3, powered: true },
        { id: 'radar', label: '雷达', short: 'RADR', current: 1, baseRequired: 1, max: 2, powered: true },
        { id: 'life', label: '维生', short: 'LIFE', current: 1, baseRequired: 1, max: 3, powered: true }
      ]
    },
    actor: {
      playerName: 'CITIZEN',
      locomotion: 'SEATED',
      crewRole: 'PILOT',
      operatorMode: 'FLIGHT',
      healthPct: 100,
      oxygenPct: 98,
      hungerPct: 76,
      thirstPct: 42,
      bodyTempC: 36.7,
      heartRateBpm: 74,
      gravityG: 1.0,
      pressureAtm: 1.0,
      intoxLevel: 0,
      externalTempC: 31,
      radiationRate: 0.02,
      breathable: true,
      locationPath: 'Stanton › Hurston › Lorville',
      jurisdiction: 'Hurston Dynamics',
      armisticeZone: true,
      crimeStat: 0,
      uecBalance: 1428500,
      contractTitle: 'Priority Courier: Area18',
      contractObjective: 'Deliver 3/5 boxes to Riker Memorial',
      contractCompleted: 3,
      contractTotal: 5,
      contractEtaSec: 1452
    }
  };
}
