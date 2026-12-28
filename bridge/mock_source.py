"""Simulated Star Citizen sc.game.telemetry.v1 source for macOS / offline testing."""

from __future__ import annotations

import math
import time
from dataclasses import dataclass, field
from typing import Any

MOCK_ACTIONS: list[dict[str, Any]] = [
    {"id": "toggle_gear", "label": "GEAR", "category": "flight", "holdable": False, "enabled": True},
    {"id": "toggle_vtol", "label": "VTOL", "category": "flight", "holdable": False, "enabled": True},
    {"id": "toggle_lights", "label": "LIGHTS", "category": "vehicle", "holdable": False, "enabled": True},
    {"id": "toggle_nv", "label": "NV", "category": "flight", "holdable": False, "enabled": True},
    {"id": "toggle_doors", "label": "DOORS", "category": "vehicle", "holdable": False, "enabled": True},
    {"id": "toggle_lock", "label": "LOCK", "category": "vehicle", "holdable": False, "enabled": True},
    {"id": "cycle_master_mode", "label": "MODE", "category": "flight", "holdable": False, "enabled": True},
    {"id": "v_invoke_ping", "label": "PING", "category": "scanner", "holdable": True, "enabled": True},
    {"id": "toggle_coupled", "label": "CPL", "category": "ifcs", "holdable": False, "enabled": True},
    {"id": "toggle_esp", "label": "ESP", "category": "ifcs", "holdable": False, "enabled": True},
    {"id": "toggle_g_safe", "label": "G-SAFE", "category": "ifcs", "holdable": False, "enabled": True},
    {"id": "toggle_cruise", "label": "CRUISE", "category": "ifcs", "holdable": False, "enabled": True},
    {"id": "toggle_speed_limiter", "label": "LIM", "category": "ifcs", "holdable": False, "enabled": True},
    {"id": "toggle_proximity", "label": "PROX", "category": "ifcs", "holdable": False, "enabled": True},
    {"id": "cycle_qt", "label": "QT DEMO", "category": "debug", "holdable": False, "enabled": True},
    {"id": "toggle_missile", "label": "MISL DEMO", "category": "debug", "holdable": False, "enabled": True},
    {"id": "simulate_hit", "label": "HIT DEMO", "category": "debug", "holdable": False, "enabled": True},
    {"id": "toggle_locomotion", "label": "ON-FOOT", "category": "debug", "holdable": False, "enabled": True},
    {"id": "cycle_ship", "label": "SHIP", "category": "debug", "holdable": False, "enabled": True},
]

QT_ORDER = ("OFF", "IDLE", "ALIGNING", "TRAVELING", "COOLDOWN")
MASTER_MODES = ("SCM", "NAV", "STEALTH")
POWER_BOOL_KEYS = (
    "powerplants",
    "engines",
    "weapons",
    "coolers",
    "lifeSupport",
    "gravityGenerators",
    "sensors",
    "shieldGenerators",
    "shieldEmitters",
)


@dataclass
class PipPool:
    id: str
    label: str
    short: str
    current: int
    base_required: int
    max_pips: int

    @property
    def powered(self) -> bool:
        return self.current >= self.base_required

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "label": self.label,
            "short": self.short,
            "current": self.current,
            "baseRequired": self.base_required,
            "max": self.max_pips,
            "powered": self.powered,
        }


def _ship_presets() -> list[dict[str, Any]]:
    return [
        {
            "name": "SABRE MK II",
            "manufacturer": "AEGS",
            "scm": 230.0,
            "faces": [94.0, 89.0, 78.0, 92.0],
            "budget": 16,
            "pools": [
                PipPool("weapons", "武器", "WPN", 3, 1, 5),
                PipPool("shields", "护盾", "SHLD", 4, 2, 6),
                PipPool("thrusters", "推进", "THR", 3, 1, 5),
                PipPool("coolers", "冷却", "COOL", 2, 1, 3),
                PipPool("radar", "雷达", "RADR", 1, 1, 2),
                PipPool("life", "维生", "LIFE", 1, 1, 3),
            ],
        },
        {
            "name": "CUTLASS BLACK",
            "manufacturer": "DRAK",
            "scm": 195.0,
            "faces": [91.0, 86.0],
            "budget": 18,
            "pools": [
                PipPool("weapons", "武器", "WPN", 3, 1, 5),
                PipPool("shields", "护盾", "SHLD", 4, 2, 5),
                PipPool("thrusters", "推进", "THR", 3, 1, 5),
                PipPool("coolers", "冷却", "COOL", 2, 1, 4),
                PipPool("radar", "雷达", "RADR", 1, 1, 2),
                PipPool("life", "维生", "LIFE", 2, 1, 3),
            ],
        },
        {
            "name": "POLARIS",
            "manufacturer": "RSI",
            "scm": 152.0,
            "faces": [96.0],
            "budget": 30,
            "pools": [
                PipPool("weapons", "武器", "WPN", 6, 2, 10),
                PipPool("shields", "护盾", "SHLD", 8, 3, 12),
                PipPool("thrusters", "推进", "THR", 5, 2, 8),
                PipPool("coolers", "冷却", "COOL", 4, 2, 6),
                PipPool("radar", "雷达", "RADR", 2, 1, 4),
                PipPool("life", "维生", "LIFE", 2, 1, 4),
            ],
        },
    ]


@dataclass
class MockTelemetrySource:
    """Generates v0.2 telemetry frames mirroring sc.game.telemetry.v1."""

    ship_index: int = 0
    ship_name: str = "SABRE MK II"
    manufacturer: str = "AEGS"
    scm_mps: float = 230.0
    health_pct: float = 96.0
    lights_on: bool = True
    doors_open: bool = False
    doors_locked: bool = True
    master_mode: str = "SCM"
    master_mode_spooled: bool = True
    gear_state: str = "RETRACTED"
    gear_timer: float = 0.0
    vtol_state: str = "RETRACTED"
    transform_state: str = "RETRACTED"
    operator_mode: str = "FLIGHT"
    gimbals_locked: bool = True
    staggered_fire: bool = False
    use_lag_pips: bool = False
    use_single_pips: bool = False
    use_fading_pips: bool = False
    precision_lines: bool = False
    magnified_ui: bool = False
    hydrogen_pct: float = 82.0
    quantum_pct: float = 67.0
    boost_reserves_pct: float = 58.0
    qt_state: str = "ALIGNING"
    qt_spool_pct: float = 78.0
    qt_calib_pct: float = 64.0
    qt_eta_sec: float = 18.0
    qt_distance_m: float = 12_600_000_000.0
    faces_pct: list[float] = field(default_factory=lambda: [94.0, 89.0, 78.0, 92.0])
    missile_alert: bool = False
    hit_timer: float = 0.0
    locomotion: str = "SEATED"
    total_budget: int = 16
    pools: list[PipPool] = field(default_factory=list)
    power_bool: dict[str, bool] = field(
        default_factory=lambda: {k: True for k in POWER_BOOL_KEYS}
    )
    ifcs: dict[str, bool] = field(
        default_factory=lambda: {
            "coupled": True,
            "esp": True,
            "gSafe": True,
            "cruise": False,
            "speedLimiter": True,
            "proximityAssist": True,
            "nightVision": False,
            "advancedHudScm": True,
            "advancedHudNav": True,
            "gravityComp": True,
            "windComp": True,
            "stability": True,
        }
    )
    _t: float = 0.0

    def __post_init__(self) -> None:
        if not self.pools:
            self._apply_ship(self.ship_index)

    def _apply_ship(self, idx: int) -> None:
        presets = _ship_presets()
        p = presets[idx % len(presets)]
        self.ship_index = idx % len(presets)
        self.ship_name = p["name"]
        self.manufacturer = p["manufacturer"]
        self.scm_mps = p["scm"]
        self.faces_pct = list(p["faces"])
        self.total_budget = p["budget"]
        self.pools = p["pools"]

    @property
    def capabilities(self) -> dict[str, bool]:
        return {
            "writeActions": True,
            "holdableActions": True,
            "powerBoolState": True,
            "powerGridControl": True,
        }

    @property
    def actions(self) -> list[dict[str, Any]]:
        return list(MOCK_ACTIONS)

    def set_power_bool(self, key: str, value: bool) -> tuple[bool, str]:
        if key == "shields":
            self.power_bool["shieldGenerators"] = bool(value)
            self.power_bool["shieldEmitters"] = bool(value)
            return True, "ok"
        if key not in self.power_bool:
            return False, "unknown_power_key"
        self.power_bool[key] = bool(value)
        return True, "ok"

    def set_pip(self, pool_id: str, target: int) -> tuple[bool, str]:
        pool = next((p for p in self.pools if p.id == pool_id), None)
        if pool is None:
            return False, "unknown_pool"
        if not isinstance(target, int) or target < 0 or target > pool.max_pips:
            return False, "out_of_range"
        used_other = sum(p.current for p in self.pools if p.id != pool_id)
        if used_other + target > self.total_budget:
            return False, "budget_exceeded"
        pool.current = target
        return True, "ok"

    def trigger_action(self, action_id: str, hold_ms: int = 0) -> tuple[bool, str]:
        if action_id == "toggle_gear":
            if self.gear_state in ("RETRACTED", "RETRACTING"):
                self.gear_state = "DEPLOYING"
                self.gear_timer = 1.4
            else:
                self.gear_state = "RETRACTING"
                self.gear_timer = 1.4
            return True, self.gear_state
        if action_id == "toggle_vtol":
            self.vtol_state = "DEPLOYED" if self.vtol_state == "RETRACTED" else "RETRACTED"
            return True, "ok"
        if action_id == "toggle_transform":
            self.transform_state = "DEPLOYED" if self.transform_state == "RETRACTED" else "RETRACTED"
            return True, self.transform_state
        if action_id == "toggle_advanced_hud":
            nxt = not self.ifcs["advancedHudScm"]
            self.ifcs["advancedHudScm"] = nxt
            self.ifcs["advancedHudNav"] = nxt
            return True, "ok"
        if action_id == "toggle_gimbals":
            self.gimbals_locked = not self.gimbals_locked
            return True, "ok"
        if action_id == "toggle_staggered":
            self.staggered_fire = not self.staggered_fire
            return True, "ok"
        if action_id == "toggle_lead_lag":
            self.use_lag_pips = not self.use_lag_pips
            return True, "ok"
        if action_id == "toggle_pip_combo":
            self.use_single_pips = not self.use_single_pips
            return True, "ok"
        if action_id == "toggle_pip_fade":
            self.use_fading_pips = not self.use_fading_pips
            return True, "ok"
        if action_id == "toggle_prec_line":
            self.precision_lines = not self.precision_lines
            return True, "ok"
        if action_id == "toggle_wpn_ui_scale":
            self.magnified_ui = not self.magnified_ui
            return True, "ok"
        if action_id == "toggle_grav_comp":
            self.ifcs["gravityComp"] = not self.ifcs["gravityComp"]
            return True, "ok"
        if action_id == "toggle_wind_comp":
            self.ifcs["windComp"] = not self.ifcs["windComp"]
            return True, "ok"
        if action_id == "toggle_stability":
            self.ifcs["stability"] = not self.ifcs["stability"]
            return True, "ok"
        if action_id in ("set_mode_flight", "set_mode_guns", "set_mode_mining", "set_mode_quantum", "set_mode_refuel", "set_mode_salvage", "set_mode_scan"):
            mode_map = {
                "set_mode_flight": "FLIGHT",
                "set_mode_guns": "COMBAT",
                "set_mode_mining": "MINING",
                "set_mode_quantum": "QT_NAV",
                "set_mode_refuel": "REFUEL",
                "set_mode_salvage": "SALVAGE",
                "set_mode_scan": "SCANNING",
            }
            self.operator_mode = mode_map[action_id]
            return True, self.operator_mode
        if action_id in ("speed_limiter_up", "speed_limiter_down"):
            delta = 10.0 if action_id == "speed_limiter_up" else -10.0
            self.scm_mps = max(50.0, min(600.0, self.scm_mps + delta))
            return True, f"{int(self.scm_mps)}m/s"
        if action_id in (
            "toggle_portlocks", "lock_ports", "unlock_ports",
            "atc_loading_area", "atc_request", "docking_request",
            "flight_ready", "reset_gmeter", "target_hail",
            "enter_turret_1", "enter_turret_2", "enter_turret_3",
            "mining_laser_type", "mining_consumable_1", "mining_consumable_2",
            "mining_consumable_3", "mining_perm_modifier", "mining_jettison_volatile",
            "salvage_gimbal_mode", "salvage_gimbal_reset",
            "salvage_spacing_inc", "salvage_spacing_dec", "salvage_spacing_axis",
            "salvage_focus_all", "salvage_focus_left", "salvage_focus_right",
            "salvage_focus_fracture", "salvage_focus_disintegrate",
            "salvage_mod_focused", "salvage_mod_left", "salvage_mod_right", "salvage_mod_structural",
            "salvage_tractor_inc", "salvage_tractor_dec",
        ):
            return True, "ok"
        if action_id == "toggle_lights":
            self.lights_on = not self.lights_on
            return True, "ok"
        if action_id == "toggle_nv":
            self.ifcs["nightVision"] = not self.ifcs["nightVision"]
            return True, "ok"
        if action_id == "toggle_doors":
            self.doors_open = not self.doors_open
            return True, "ok"
        if action_id == "toggle_lock":
            self.doors_locked = not self.doors_locked
            return True, "ok"
        if action_id == "cycle_master_mode":
            idx = MASTER_MODES.index(self.master_mode)
            self.master_mode = MASTER_MODES[(idx + 1) % len(MASTER_MODES)]
            return True, self.master_mode
        if action_id == "v_invoke_ping":
            return True, f"ping_sent(hold_ms={min(max(0, hold_ms), 10000)})"
        if action_id == "toggle_coupled":
            self.ifcs["coupled"] = not self.ifcs["coupled"]
            return True, "ok"
        if action_id == "toggle_esp":
            self.ifcs["esp"] = not self.ifcs["esp"]
            return True, "ok"
        if action_id == "toggle_g_safe":
            self.ifcs["gSafe"] = not self.ifcs["gSafe"]
            return True, "ok"
        if action_id == "toggle_cruise":
            self.ifcs["cruise"] = not self.ifcs["cruise"]
            return True, "ok"
        if action_id == "toggle_speed_limiter":
            self.ifcs["speedLimiter"] = not self.ifcs["speedLimiter"]
            return True, "ok"
        if action_id == "toggle_proximity":
            self.ifcs["proximityAssist"] = not self.ifcs["proximityAssist"]
            return True, "ok"
        if action_id == "cycle_qt":
            idx = QT_ORDER.index(self.qt_state)
            self.qt_state = QT_ORDER[(idx + 1) % len(QT_ORDER)]
            if self.qt_state == "ALIGNING":
                self.qt_spool_pct = 78.0
                self.qt_calib_pct = 64.0
            elif self.qt_state == "TRAVELING":
                self.qt_spool_pct = 100.0
                self.qt_calib_pct = 100.0
                self.qt_eta_sec = 18.0
                self.qt_distance_m = 4_200_000_000.0
            elif self.qt_state in ("OFF", "IDLE"):
                self.qt_spool_pct = 0.0
                self.qt_calib_pct = 0.0
            return True, self.qt_state
        if action_id == "toggle_missile":
            self.missile_alert = not self.missile_alert
            return True, "ok"
        if action_id == "simulate_hit":
            self.hit_timer = 1.4
            self.faces_pct[0] = max(12.0, self.faces_pct[0] - 28.0)
            return True, "ok"
        if action_id == "toggle_locomotion":
            self.locomotion = "ON_FOOT" if self.locomotion == "SEATED" else "SEATED"
            return True, self.locomotion
        if action_id == "cycle_ship":
            self._apply_ship(self.ship_index + 1)
            return True, self.ship_name
        return False, "unknown_action"

    def step(self, dt: float) -> dict[str, Any]:
        self._t += dt

        if self.gear_timer > 0.0:
            self.gear_timer = max(0.0, self.gear_timer - dt)
            if self.gear_timer == 0.0:
                if self.gear_state == "DEPLOYING":
                    self.gear_state = "DEPLOYED"
                elif self.gear_state == "RETRACTING":
                    self.gear_state = "RETRACTED"

        if self.hit_timer > 0.0:
            self.hit_timer = max(0.0, self.hit_timer - dt)

        # Regenerate shields slowly when shield generator & emitter are online
        if self.power_bool["shieldGenerators"] and self.power_bool["shieldEmitters"]:
            self.faces_pct = [min(100.0, f + 2.4 * dt) for f in self.faces_pct]

        shield_level = sum(self.faces_pct) / len(self.faces_pct)

        if self.qt_state == "TRAVELING":
            self.qt_eta_sec = max(0.0, self.qt_eta_sec - dt)
            self.qt_distance_m = max(0.0, self.qt_distance_m - 230_000_000.0 * dt)
            self.quantum_pct = max(5.0, self.quantum_pct - 0.14 * dt)
            if self.qt_eta_sec <= 0.0:
                self.qt_state = "COOLDOWN"

        speed_mps = 0.0
        if self.locomotion == "SEATED":
            if self.qt_state == "TRAVELING":
                speed_mps = 218000.0
            elif self.master_mode == "NAV":
                speed_mps = 960.0 + math.sin(self._t * 0.7) * 28.0
            elif self.gear_state == "DEPLOYED":
                speed_mps = 18.0 + math.sin(self._t * 0.6) * 4.0
            else:
                speed_mps = self.scm_mps * 0.90 + math.sin(self._t * 1.1) * 14.0

        heading_deg = (247.0 + math.sin(self._t * 0.25) * 6.0) % 360.0
        altitude_m = 4.0 if self.gear_state == "DEPLOYED" else 1842.0 + math.sin(self._t * 0.4) * 120.0
        radar_alt_m = max(2.0, altitude_m - 1430.0)
        vsi_mps = math.cos(self._t * 0.4) * 12.4
        g_cur = 2.1 + abs(math.sin(self._t * 0.8)) * 0.9

        annunciators = {
            "pwr": "NOMINAL" if self.power_bool["powerplants"] else "OFF",
            "wpn": "NOMINAL" if self.power_bool["weapons"] else "OFF",
            "thr": "NOMINAL" if self.power_bool["engines"] else "OFF",
            "shld": (
                "OFF"
                if not self.power_bool["shieldGenerators"]
                else ("MAJOR_FLASHING" if self.hit_timer > 0.0 else "NOMINAL")
            ),
            "cool": "NOMINAL" if self.power_bool["coolers"] else "MINOR_FLASHING",
            "qdrv": (
                "OFF"
                if self.qt_state == "OFF"
                else ("MINOR_ON" if self.qt_state == "COOLDOWN" else "NOMINAL")
            ),
            "radr": "NOMINAL" if self.power_bool["sensors"] else "OFF",
            "prox": "OFF",
            "hit": "MAJOR_FLASHING" if self.hit_timer > 0.0 else "OFF",
            "misl": "MAJOR_FLASHING" if self.missile_alert else "OFF",
        }

        used_budget = sum(p.current for p in self.pools)

        return {
            "type": "telemetry",
            "ts": int(time.time() * 1000),
            "annunciators": annunciators,
            "vehicle": {
                "name": self.ship_name,
                "manufacturer": self.manufacturer,
                "healthPct": round(self.health_pct, 1),
                "lightsOn": self.lights_on,
                "doorsOpen": self.doors_open,
                "doorsLocked": self.doors_locked,
                "masterMode": self.master_mode,
                "masterModeSpooled": self.master_mode_spooled,
                "gearState": self.gear_state,
                "vtolState": self.vtol_state,
                "transformState": self.transform_state,
                "isLanded": False,
                "flight": {
                    "speedMps": round(speed_mps, 1),
                    "scmMps": round(self.scm_mps, 1),
                    "altitudeM": round(altitude_m, 0),
                    "radarAltitudeM": round(radar_alt_m, 0),
                    "vsiMps": round(vsi_mps, 1),
                    "headingDeg": round(heading_deg, 1),
                    "gCurrent": round(g_cur, 1),
                    "gPeak": 5.8,
                    "atmosphericDensity": 0.84,
                    "hydrogenPct": round(self.hydrogen_pct, 1),
                    "quantumPct": round(self.quantum_pct, 1),
                    "boostEngaged": False,
                    "boostOutputPct": 0.0,
                    "boostReservesPct": round(self.boost_reserves_pct, 1),
                    "boostCritical": self.boost_reserves_pct < 15.0,
                },
                "ifcs": dict(self.ifcs),
                "quantum": {
                    "state": self.qt_state,
                    "spoolPct": round(self.qt_spool_pct, 1),
                    "calibrationPct": round(self.qt_calib_pct, 1),
                    "destination": "DAYMAR · OM-4" if self.qt_state != "OFF" else "",
                    "etaSec": round(self.qt_eta_sec, 1),
                    "remainingDistanceM": round(self.qt_distance_m, 0),
                },
                "shields": {
                    "levelPct": round(shield_level, 1),
                    "facesPct": [round(f, 1) for f in self.faces_pct],
                },
                "powerBool": dict(self.power_bool),
            },
            "weapons": {
                "presetName": "ALL WPN",
                "readyCount": 4 if self.power_bool["weapons"] else 0,
                "totalCount": 4,
                "gimbalsLocked": self.gimbals_locked,
                "staggeredFire": self.staggered_fire,
                "useLagPips": self.use_lag_pips,
                "useSinglePips": self.use_single_pips,
                "useFadingPips": self.use_fading_pips,
                "precisionLines": self.precision_lines,
                "magnifiedUi": self.magnified_ui,
                "decoyCount": 48,
                "noiseCount": 5,
                "items": [
                    {"name": "CF-337 Panther #1", "isPowered": self.power_bool["weapons"], "readyToFire": self.power_bool["weapons"], "containedInPreset": True},
                    {"name": "CF-337 Panther #2", "isPowered": self.power_bool["weapons"], "readyToFire": self.power_bool["weapons"], "containedInPreset": True},
                    {"name": "NN-14 Neutron #1", "isPowered": self.power_bool["weapons"], "readyToFire": self.power_bool["weapons"], "containedInPreset": True},
                    {"name": "NN-14 Neutron #2", "isPowered": self.power_bool["weapons"], "readyToFire": self.power_bool["weapons"], "containedInPreset": True},
                ],
            },
            "powerGrid": {
                "totalBudget": self.total_budget,
                "usedBudget": used_budget,
                "pool": [p.to_dict() for p in self.pools],
            },
            "actor": {
                "playerName": "CITIZEN",
                "locomotion": self.locomotion,
                "crewRole": "PILOT" if self.locomotion == "SEATED" else "NONE",
                "operatorMode": self.operator_mode if self.locomotion == "SEATED" else "NONE",
                "healthPct": 100.0,
                "oxygenPct": 98.0,
                "hungerPct": 76.0,
                "thirstPct": 42.0,
                "bodyTempC": 36.7,
                "heartRateBpm": 74.0,
                "gravityG": 1.0,
                "pressureAtm": 1.0,
                "intoxLevel": 0,
                "externalTempC": 31.0,
                "radiationRate": 0.02,
                "breathable": True,
                "locationPath": "Stanton › Hurston › Lorville",
                "jurisdiction": "Hurston Dynamics",
                "armisticeZone": True,
                "crimeStat": 0,
                "uecBalance": 1428500,
                "contractTitle": "Priority Courier: Area18",
                "contractObjective": "Deliver 3/5 boxes to Riker Memorial",
                "contractCompleted": 3,
                "contractTotal": 5,
                "contractEtaSec": 1452,
            },
        }
