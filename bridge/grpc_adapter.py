"""Star Citizen official local gRPC Telemetry API adapter (127.0.0.1:2942).

Strictly mirrors `sc.game.telemetry.v1` from `cig-oss/starcitizen-sdk`:
- Metadata auth: `("authorization", f"Bearer {passphrase}")` (case-sensitive).
- RPCs:
  - `TelemetryStream` (20 Hz stream)
  - `ListTriggerableActions`
  - `TriggerGameAction` (supports `hold_ms`, clamped to 10_000 ms)
- Intentionally ignores `GameDebugInfo` (no FPS / VRAM / Ping / Server FPS).
"""

from __future__ import annotations

import logging
import math
import sys
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

logger = logging.getLogger("stardeck-grpc")

PROTO_OUT_DIR = Path(__file__).resolve().parent / "proto" / "generated"

# Verified against live Star Citizen ListTriggerableActions (191 actions).
ACTION_CANDIDATES: dict[str, tuple[str, ...]] = {
    "toggle_gear": ("v_toggle_landing_system",),
    "toggle_vtol": ("v_vtol_toggle",),
    "toggle_transform": ("v_transform_cycle",),
    "toggle_lights": ("v_lights",),
    "toggle_nv": ("v_light_amplification_toggle",),
    "toggle_doors": ("v_toggle_all_doors",),
    "toggle_lock": ("v_toggle_all_doorlocks",),
    "toggle_portlocks": ("v_toggle_all_portlocks",),
    "lock_ports": ("v_lock_all_ports",),
    "unlock_ports": ("v_unlock_all_ports",),
    "cycle_master_mode": ("v_master_mode_cycle",),
    "cycle_qt": ("v_toggle_qdrive_engagement",),
    "v_invoke_ping": ("v_invoke_ping",),
    "toggle_coupled": ("v_ifcs_vector_decoupling_toggle",),
    "toggle_esp": ("v_ifcs_toggle_esp",),
    "toggle_g_safe": ("v_ifcs_toggle_gforce_safety",),
    "toggle_speed_limiter": ("v_ifcs_speed_limiter_toggle",),
    "speed_limiter_up": ("v_ifcs_speed_limiter_up",),
    "speed_limiter_down": ("v_ifcs_speed_limiter_down",),
    "toggle_proximity": ("v_ifcs_proximity_assist_toggle",),
    "toggle_grav_comp": ("v_ifcs_gravity_compensation_toggle",),
    "toggle_wind_comp": ("v_ifcs_wind_compensation_toggle",),
    "toggle_stability": ("v_ifcs_stability_toggle",),
    "toggle_advanced_hud": ("v_flight_advanced_hud_toggle",),
    "toggle_gimbals": ("v_weapon_gimbals_state_toggle",),
    "toggle_staggered": ("v_weapon_staggered_fire_toggle",),
    "toggle_lead_lag": ("v_weapon_pip_toggle_lead_lag",),
    "set_pip_lead": ("v_weapon_pip_set_lead",),
    "set_pip_lag": ("v_weapon_pip_set_lag",),
    "toggle_pip_combo": ("v_weapon_pip_combination_type_toggle",),
    "toggle_pip_fade": ("v_weapon_pip_fade_toggle",),
    "toggle_prec_line": ("v_weapon_pip_prec_line_toggle",),
    "toggle_wpn_ui_scale": ("v_weapon_ui_scale_toggle",),
    "enter_turret_1": ("v_enter_remote_turret_1",),
    "enter_turret_2": ("v_enter_remote_turret_2",),
    "enter_turret_3": ("v_enter_remote_turret_3",),
    "set_mode_flight": ("v_set_flight_mode",),
    "set_mode_guns": ("v_set_guns_mode",),
    "set_mode_mining": ("v_set_mining_mode",),
    "set_mode_quantum": ("v_set_quantum_mode",),
    "set_mode_refuel": ("v_set_refuel_mode",),
    "set_mode_salvage": ("v_set_salvage_mode",),
    "set_mode_scan": ("v_set_scan_mode",),
    "flight_ready": ("v_flightready",),
    "atc_request": ("v_atc_request",),
    "atc_loading_area": ("v_atc_loading_area_request",),
    "docking_request": ("v_toggle_docking_request",),
    "reset_gmeter": ("v_ifcs_reset_gmeter_max",),
    "trigger_scan": ("v_scanning_trigger_scan",),
    "target_hail": ("v_target_hail",),
    # Verified spaceship_mining (6 actions)
    "mining_laser_type": ("v_toggle_mining_laser_type",),
    "mining_consumable_1": ("v_mining_use_consumable1",),
    "mining_consumable_2": ("v_mining_use_consumable2",),
    "mining_consumable_3": ("v_mining_use_consumable3",),
    "mining_perm_modifier": ("v_mining_use_permanent_modifier",),
    "mining_jettison_volatile": ("v_jettison_volatile_cargo",),
    # Verified spaceship_salvage (16 actions)
    "salvage_gimbal_mode": ("v_salvage_toggle_gimbal_mode",),
    "salvage_gimbal_reset": ("v_salvage_reset_gimbal",),
    "salvage_spacing_inc": ("v_salvage_increase_beam_spacing",),
    "salvage_spacing_dec": ("v_salvage_decrease_beam_spacing",),
    "salvage_spacing_axis": ("v_salvage_toggle_beam_spacing_axis",),
    "salvage_focus_all": ("v_salvage_focus_all_heads",),
    "salvage_focus_left": ("v_salvage_focus_left",),
    "salvage_focus_right": ("v_salvage_focus_right",),
    "salvage_focus_fracture": ("v_salvage_focus_fracture",),
    "salvage_focus_disintegrate": ("v_salvage_focus_disintegrate",),
    "salvage_mod_focused": ("v_salvage_cycle_modifiers_focused",),
    "salvage_mod_left": ("v_salvage_cycle_modifiers_left",),
    "salvage_mod_right": ("v_salvage_cycle_modifiers_right",),
    "salvage_mod_structural": ("v_salvage_cycle_modifiers_structural",),
    "salvage_tractor_inc": ("tractor_beam_vehicle_increase_distance",),
    "salvage_tractor_dec": ("tractor_beam_vehicle_decrease_distance",),
    "power:powerplants": ("v_power_toggle",),
    "power:weapons": ("v_power_toggle_weapons",),
    "power:engines": ("v_power_toggle_thrusters",),
    "power:shields": ("v_power_toggle_shields",),
    "power:shieldGenerators": ("v_power_toggle_shields",),
    "power:shieldEmitters": ("v_power_toggle_shields",),
}

# Verified absolute on/off setters exposed by Star Citizen v1 Telemetry API.
# key -> (on_action, off_action, toggle_fallback)
POWER_SETTERS: dict[str, tuple[str, str, str]] = {
    "powerplants": ("v_power_set_on", "v_power_set_off", "v_power_toggle"),
    "weapons": ("v_power_set_weapons_on", "v_power_set_weapons_off", "v_power_toggle_weapons"),
    "engines": ("v_power_set_thrusters_on", "v_power_set_thrusters_off", "v_power_toggle_thrusters"),
    "shields": ("v_power_set_shields_on", "v_power_set_shields_off", "v_power_toggle_shields"),
    "shieldGenerators": ("v_power_set_shields_on", "v_power_set_shields_off", "v_power_toggle_shields"),
    "shieldEmitters": ("v_power_set_shields_on", "v_power_set_shields_off", "v_power_toggle_shields"),
}

_ANNUN_MAP = {
    0: "OFF",
    1: "NOMINAL",
    2: "OFF",
    3: "MINOR_FLASHING",
    4: "MINOR_ON",
    5: "MAJOR_FLASHING",
    6: "MAJOR_ON",
}

_DEPLOY_MAP = {
    0: "RETRACTED",
    1: "RETRACTED",
    2: "DEPLOYING",
    3: "DEPLOYED",
    4: "RETRACTING",
}

_MASTER_MODE_MAP = {
    0: "SCM",
    1: "NAV",
    2: "SCM",
    3: "STEALTH",
}

_QT_STATE_MAP = {
    0: "OFF",
    1: "OFF",
    2: "IDLE",
    3: "ALIGNING",
    4: "TRAVELING",
    5: "COOLDOWN",
}

_LOCO_MAP = {
    0: "ON_FOOT",
    1: "ON_FOOT",
    2: "EVA",
    3: "SEATED",
}

_ROLE_MAP = {
    0: "NONE",
    1: "PILOT",
    2: "GUNNER",
    3: "CREW",
}

_OP_MODE_MAP = {
    0: "NONE",
    1: "INACTIVE",
    2: "FLIGHT",
    3: "COMBAT",
    4: "TURRET",
    5: "MISSILE",
    6: "SCANNING",
    7: "MINING",
    8: "QT_NAV",
    9: "REFUEL",
    11: "SALVAGE",
}


@dataclass
class GrpcConfig:
    host: str = "127.0.0.1"
    port: int = 2942
    passphrase: str = ""
    use_tls: bool = False  # Default plaintext loopback; pass --tls if your build requires TLS


def build_auth_metadata(passphrase: str) -> list[tuple[str, str]]:
    """Build gRPC metadata required by GameTelemetryService."""
    return [("authorization", f"Bearer {passphrase}")]


def _enum_name(enum_map: dict[int, str], val: Any, default: str) -> str:
    try:
        return enum_map.get(int(val), default)
    except (TypeError, ValueError):
        return default


def _pct(val: float) -> float:
    return round(max(0.0, min(100.0, float(val) * 100.0)), 1)


OUT_OF_RANGE_SENTINEL = -1.0
ALT_OUT_OF_RANGE_SENTINEL = -999999.0


def _clean_altitude(val: Any, *, zero_above: float, allow_negative: bool = False, out_of_range_val: float = 0.0) -> float:
    if val is None:
        return out_of_range_val
    try:
        num = float(val)
    except (TypeError, ValueError):
        return out_of_range_val
    if not math.isfinite(num) or abs(num) >= zero_above:
        return out_of_range_val
    if not allow_negative and num < 0.0:
        return out_of_range_val
    return round(num, 0)


def _has(msg: Any, field_name: str) -> bool:
    if msg is None:
        return False
    has_field = getattr(msg, "HasField", None)
    if callable(has_field):
        try:
            return bool(has_field(field_name))
        except ValueError:
            return hasattr(msg, field_name)
    return getattr(msg, field_name, None) is not None


def _gauge_pct(gauge: Any) -> float:
    if gauge is None:
        return 0.0
    max_val = float(getattr(gauge, "max", 0.0) or 0.0)
    cur_val = float(getattr(gauge, "current", 0.0) or 0.0)
    if max_val <= 0.0:
        return 0.0
    return round(max(0.0, min(100.0, (cur_val / max_val) * 100.0)), 1)


def map_proto_frame_to_v2(
    resp: Any,
    last_contract: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Convert a `sc.game.telemetry.v1.TelemetryStreamResponse` into API_CONTRACT v0.2 JSON.

    Works with real generated protobuf objects and duck-typed test doubles.
    """
    now_ms = int(time.time() * 1000)

    # Defaults for when player is on foot (no VehicleFrame present)
    annun = {k: "OFF" for k in ("pwr", "wpn", "thr", "shld", "cool", "qdrv", "radr", "prox", "hit", "misl")}
    vehicle: dict[str, Any] = {
        "name": "NO VEHICLE",
        "manufacturer": "--",
        "healthPct": 0.0,
        "lightsOn": False,
        "doorsOpen": False,
        "doorsLocked": False,
        "masterMode": "SCM",
        "masterModeSpooled": False,
        "gearState": "RETRACTED",
        "vtolState": "RETRACTED",
        "transformState": "RETRACTED",
        "isLanded": False,
        "flight": {
            "speedMps": 0.0,
            "scmMps": 230.0,
            "altitudeM": 0.0,
            "radarAltitudeM": 0.0,
            "vsiMps": 0.0,
            "headingDeg": 0.0,
            "gCurrent": 0.0,
            "gPeak": 0.0,
            "atmosphericDensity": 0.0,
            "hydrogenPct": 0.0,
            "quantumPct": 0.0,
            "boostEngaged": False,
            "boostOutputPct": 0.0,
            "boostReservesPct": 0.0,
            "boostCritical": False,
        },
        "ifcs": {
            "coupled": True,
            "esp": False,
            "gSafe": True,
            "cruise": False,
            "speedLimiter": False,
            "proximityAssist": False,
            "nightVision": False,
            "advancedHudScm": False,
            "advancedHudNav": False,
            "gravityComp": True,
            "windComp": True,
            "stability": True,
        },
        "quantum": {
            "state": "OFF",
            "spoolPct": 0.0,
            "calibrationPct": 0.0,
            "destination": "",
            "etaSec": 0.0,
            "remainingDistanceM": 0.0,
        },
        "shields": {"levelPct": 0.0, "facesPct": [0.0, 0.0, 0.0, 0.0]},
        "powerBool": {
            "powerplants": False,
            "engines": False,
            "weapons": False,
            "coolers": False,
            "lifeSupport": False,
            "gravityGenerators": False,
            "sensors": False,
            "shieldGenerators": False,
            "shieldEmitters": False,
        },
    }

    if _has(resp, "vehicle") and _has(resp.vehicle, "state"):
        st = resp.vehicle.state
        raw_name = str(getattr(st, "name", "") or "").strip()
        raw_cls = str(getattr(st, "class_name", "") or "").strip()
        raw_mfr = str(getattr(st, "manufacturer", "") or "").strip()
        raw_vtype = int(getattr(st, "type", 0) or 0)
        fallback_cls = raw_cls.replace("_", " ").strip()
        if raw_name and not raw_name.startswith("@"):
            vehicle["name"] = raw_name
        elif fallback_cls:
            vehicle["name"] = fallback_cls
        else:
            vehicle["name"] = "GROUND VEH" if raw_vtype in (2, 3) else "VEHICLE"
        if raw_mfr and not raw_mfr.startswith("@"):
            vehicle["manufacturer"] = raw_mfr
        elif "_" in raw_cls:
            vehicle["manufacturer"] = raw_cls.split("_", 1)[0].upper()
        else:
            vehicle["manufacturer"] = "GND" if raw_vtype in (2, 3) else "SC"
        vehicle["lightsOn"] = bool(getattr(st, "lights_enabled", False))
        if _has(st, "health"):
            vehicle["healthPct"] = _pct(st.health)
        if _has(st, "doors"):
            vehicle["doorsOpen"] = int(getattr(st.doors, "open_state", 0)) == 1
            vehicle["doorsLocked"] = int(getattr(st.doors, "lock_state", 0)) == 2
        if _has(st, "annunciators"):
            a = st.annunciators
            for key in annun:
                annun[key] = _enum_name(_ANNUN_MAP, getattr(a, key, 0), "OFF")
        if _has(st, "master_mode"):
            vehicle["masterMode"] = _enum_name(_MASTER_MODE_MAP, getattr(st.master_mode, "mode", 2), "SCM")
            vehicle["masterModeSpooled"] = bool(getattr(st.master_mode, "spooled", False))
        if _has(st, "power"):
            p = st.power
            vehicle["powerBool"] = {
                "powerplants": bool(getattr(p, "powerplants", False)),
                "engines": bool(getattr(p, "engines", False)),
                "weapons": bool(getattr(p, "weapons", False)),
                "coolers": bool(getattr(p, "coolers", False)),
                "lifeSupport": bool(getattr(p, "life_support", False)),
                "gravityGenerators": bool(getattr(p, "gravity_generators", False)),
                "sensors": bool(getattr(p, "sensors", False)),
                "shieldGenerators": bool(getattr(p, "shield_generators", False)),
                "shieldEmitters": bool(getattr(p, "shield_emitters", False)),
            }
        if _has(st, "shields"):
            faces = [_pct(f) for f in getattr(st.shields, "faces", [])]
            level_pct = _pct(getattr(st.shields, "level", 0.0))
            vehicle["shields"] = {
                "levelPct": level_pct,
                "facesPct": faces if faces else [level_pct],
            }
        if _has(st, "quantum_travel"):
            qt = st.quantum_travel
            dest_name = getattr(qt.destination, "display_name", "") if _has(qt, "destination") else ""
            raw_qt_state = int(getattr(qt, "state", 0) or 0)
            spool_pct = _pct(getattr(qt, "spool_ratio", 0.0))
            calib_pct = _pct(getattr(qt, "calibration_ratio", 0.0))
            qt_state = _enum_name(_QT_STATE_MAP, raw_qt_state, "OFF")
            in_nav = vehicle["masterMode"] == "NAV"
            # Live SC keeps raw_state=2 (IDLE) while spooling, calibrating, AND even once fully
            # locked at spool=100% / calib=100%; raw_state=3 only flashes ~1s before TRAVELING.
            if qt_state in ("OFF", "IDLE") and in_nav and (
                calib_pct > 0.0 or (0.0 < spool_pct < 100.0) or bool(dest_name)
            ):
                qt_state = "ALIGNING"
            vehicle["quantum"] = {
                "state": qt_state,
                "spoolPct": spool_pct,
                "calibrationPct": calib_pct,
                "destination": dest_name,
                "etaSec": round(float(getattr(qt, "eta_seconds", 0.0) or 0.0), 1),
                "remainingDistanceM": round(float(getattr(qt, "remaining_distance_m", 0.0) or 0.0), 0),
            }
        if _has(st, "flight"):
            fl = st.flight
            if _has(fl, "state"):
                vehicle["gearState"] = _enum_name(_DEPLOY_MAP, getattr(fl.state, "gear", 1), "RETRACTED")
                vehicle["vtolState"] = _enum_name(_DEPLOY_MAP, getattr(fl.state, "vtol", 1), "RETRACTED")
                vehicle["transformState"] = _enum_name(_DEPLOY_MAP, getattr(fl.state, "transformation", 1), "RETRACTED")
                vehicle["isLanded"] = bool(getattr(fl.state, "is_landed", False))
            if _has(fl, "settings"):
                fs = fl.settings
                vehicle["ifcs"] = {
                    "coupled": bool(getattr(getattr(fs, "ifcs_coupled", None), "active", False)),
                    "esp": bool(getattr(getattr(fs, "ifcs_esp", None), "active", False)),
                    "gSafe": bool(getattr(getattr(fs, "ifcs_g_safe", None), "active", False)),
                    "cruise": bool(getattr(getattr(fs, "ifcs_cruise_mode", None), "active", False)),
                    "speedLimiter": bool(getattr(getattr(fs, "ifcs_speed_limiter", None), "active", False)),
                    "proximityAssist": bool(getattr(getattr(fs, "ifcs_proximity_assist", None), "active", False)),
                    "nightVision": bool(getattr(fs, "flight_light_amplification", False)),
                    "advancedHudScm": bool(getattr(fs, "advanced_hud_enabled_scm", False)),
                    "advancedHudNav": bool(getattr(fs, "advanced_hud_enabled_nav", False)),
                    "gravityComp": bool(getattr(getattr(fs, "ifcs_gravity_compensation", None), "active", False)),
                    "windComp": bool(getattr(getattr(fs, "ifcs_wind_compensation", None), "active", False)),
                    "stability": bool(getattr(getattr(fs, "ifcs_stability", None), "active", False)),
                }
            if _has(fl, "instruments"):
                inst = fl.instruments
                boost = getattr(inst, "boost", None)
                gm = getattr(inst, "g_meter", None)
                vehicle["flight"] = {
                    "speedMps": round(float(getattr(inst, "speed", 0.0) or 0.0), 1),
                    "scmMps": 230.0,
                    "altitudeM": _clean_altitude(
                        getattr(inst, "altitude", None) if _has(inst, "altitude") else None,
                        zero_above=1_000_000_000.0,
                        allow_negative=True,
                        out_of_range_val=ALT_OUT_OF_RANGE_SENTINEL,
                    ),
                    "radarAltitudeM": _clean_altitude(
                        getattr(inst, "radar_altitude", None),
                        zero_above=1_000_000.0,
                        allow_negative=False,
                        out_of_range_val=OUT_OF_RANGE_SENTINEL,
                    ),
                    "vsiMps": round(float(getattr(inst, "vertical_speed_indicator", 0.0) or 0.0), 1),
                    "headingDeg": round(float(getattr(inst, "heading", 0.0) or 0.0), 1),
                    "gCurrent": round(float(getattr(gm, "current", 0.0) or 0.0), 1),
                    "gPeak": round(float(getattr(gm, "max", 0.0) or 0.0), 1),
                    "atmosphericDensity": round(float(getattr(inst, "atmospheric_density", 0.0) or 0.0), 2),
                    "hydrogenPct": _pct(getattr(inst, "hydrogen_fuel", 0.0)),
                    "quantumPct": _pct(getattr(inst, "quantum_fuel", 0.0)),
                    "boostEngaged": bool(getattr(boost, "engaged", False)) if boost else False,
                    "boostOutputPct": _pct(getattr(boost, "output", 0.0)) if boost else 0.0,
                    "boostReservesPct": _pct(getattr(boost, "reserves", 0.0)) if boost else 0.0,
                    "boostCritical": bool(getattr(boost, "critical", False)) if boost else False,
                }

    weapons: dict[str, Any] = {
        "presetName": "--",
        "readyCount": 0,
        "totalCount": 0,
        "gimbalsLocked": False,
        "staggeredFire": False,
        "useLagPips": False,
        "useSinglePips": False,
        "useFadingPips": False,
        "precisionLines": False,
        "magnifiedUi": False,
        "decoyCount": 0,
        "noiseCount": 0,
        "items": [],
    }
    if _has(resp, "weapons"):
        wf = resp.weapons
        wpn_list = list(getattr(wf, "weapons", []))
        ready_cnt = sum(1 for w in wpn_list if bool(getattr(w, "ready_to_fire", False)))
        decoy_cnt = 0
        noise_cnt = 0
        for cm in getattr(wf, "countermeasures", []):
            cm_type = int(getattr(cm, "type", 0))
            amt = int(getattr(cm, "amount", 0))
            if cm_type == 1:
                decoy_cnt += amt
            elif cm_type == 2:
                noise_cnt += amt
        ws = getattr(wf, "settings", None)
        weapons = {
            "presetName": getattr(wf, "preset_name", "") or "ALL WPN",
            "readyCount": ready_cnt,
            "totalCount": len(wpn_list),
            "gimbalsLocked": bool(getattr(ws, "gimbals_locked", False)),
            "staggeredFire": bool(getattr(ws, "staggered_fire", False)),
            "useLagPips": bool(getattr(ws, "use_lag_pips", False)),
            "useSinglePips": bool(getattr(ws, "use_single_pips", False)),
            "useFadingPips": bool(getattr(ws, "use_fading_pips", False)),
            "precisionLines": bool(getattr(ws, "precision_lines", False)),
            "magnifiedUi": bool(getattr(ws, "magnified_ui", False)),
            "decoyCount": decoy_cnt,
            "noiseCount": noise_cnt,
            "items": [
                {
                    "name": str(getattr(w, "name", "") or "Weapon"),
                    "isPowered": bool(getattr(w, "is_powered", False)),
                    "readyToFire": bool(getattr(w, "ready_to_fire", False)),
                    "containedInPreset": bool(getattr(w, "contained_in_preset", False)),
                }
                for w in wpn_list[:8]
            ],
        }

    # Build read-only mirror rows in powerGrid reflecting live v1 bool power states
    pb = vehicle["powerBool"]
    power_rows = [
        {"id": "weapons", "label": "武器", "short": "WPN", "current": 1 if pb["weapons"] else 0, "baseRequired": 1, "max": 1, "powered": pb["weapons"]},
        {"id": "shields", "label": "护盾", "short": "SHLD", "current": 1 if (pb["shieldGenerators"] and pb["shieldEmitters"]) else 0, "baseRequired": 1, "max": 1, "powered": pb["shieldGenerators"] and pb["shieldEmitters"]},
        {"id": "thrusters", "label": "推进", "short": "THR", "current": 1 if pb["engines"] else 0, "baseRequired": 1, "max": 1, "powered": pb["engines"]},
        {"id": "coolers", "label": "冷却", "short": "COOL", "current": 1 if pb["coolers"] else 0, "baseRequired": 1, "max": 1, "powered": pb["coolers"]},
        {"id": "radar", "label": "雷达", "short": "RADR", "current": 1 if pb["sensors"] else 0, "baseRequired": 1, "max": 1, "powered": pb["sensors"]},
        {"id": "life", "label": "维生", "short": "LIFE", "current": 1 if pb["lifeSupport"] else 0, "baseRequired": 1, "max": 1, "powered": pb["lifeSupport"]},
    ]
    power_grid = {
        "totalBudget": len(power_rows),
        "usedBudget": sum(int(r["current"]) for r in power_rows),
        "pool": power_rows,
    }

    actor: dict[str, Any] = {
        "playerName": "",
        "locomotion": "ON_FOOT",
        "crewRole": "NONE",
        "operatorMode": "NONE",
        "healthPct": 0.0,
        "oxygenPct": 0.0,
        "hungerPct": 0.0,
        "thirstPct": 0.0,
        "bodyTempC": 37.0,
        "heartRateBpm": 0.0,
        "gravityG": 0.0,
        "pressureAtm": 0.0,
        "intoxLevel": 0,
        "externalTempC": 0.0,
        "radiationRate": 0.0,
        "breathable": False,
        "locationPath": "",
        "jurisdiction": "",
        "armisticeZone": False,
        "crimeStat": 0,
        "uecBalance": 0,
        "contractTitle": "",
        "contractObjective": "",
        "contractCompleted": 0,
        "contractTotal": 0,
        "contractEtaSec": 0,
    }
    if _has(resp, "actor"):
        af = resp.actor
        if _has(af, "vitals"):
            vt = af.vitals
            actor["healthPct"] = _gauge_pct(getattr(vt, "health", None))
            actor["oxygenPct"] = _gauge_pct(getattr(vt, "oxygen", None))
            actor["hungerPct"] = _gauge_pct(getattr(vt, "hunger", None))
            actor["thirstPct"] = _gauge_pct(getattr(vt, "thirst", None))
            actor["bodyTempC"] = round(float(getattr(getattr(vt, "body_temperature", None), "current", 37.0) or 37.0), 1)
            actor["heartRateBpm"] = round(float(getattr(vt, "heart_rate", 0.0) or 0.0), 0)
            actor["gravityG"] = round(float(getattr(vt, "gravity", 0.0) or 0.0), 2)
            actor["pressureAtm"] = round(float(getattr(vt, "pressure", 0.0) or 0.0), 2)
            actor["intoxLevel"] = int(getattr(vt, "intoxication_level", 0) or 0)
        if _has(af, "environment"):
            env = af.environment
            actor["externalTempC"] = round(float(getattr(env, "external_temperature", 0.0) or 0.0), 1)
            actor["radiationRate"] = round(float(getattr(env, "ambient_radiation_rate", 0.0) or 0.0), 2)
            actor["breathable"] = bool(getattr(env, "breathable_atmosphere", False))
        if _has(af, "state"):
            ast = af.state
            actor["playerName"] = getattr(ast, "player_name", "") or ""
            actor["locomotion"] = _enum_name(_LOCO_MAP, getattr(ast, "locomotion", 1), "ON_FOOT")
            actor["crewRole"] = _enum_name(_ROLE_MAP, getattr(ast, "crew_role", 0), "NONE")
            actor["operatorMode"] = _enum_name(_OP_MODE_MAP, getattr(ast, "operator_mode", 0), "NONE")
            actor["crimeStat"] = int(getattr(ast, "crime_stat", 0) or 0)
            actor["uecBalance"] = int(getattr(ast, "uec_balance", 0) or 0)
            if _has(ast, "location"):
                loc = ast.location
                names = [getattr(n, "display_name", "") for n in getattr(loc, "hierarchy", []) if getattr(n, "display_name", "")]
                actor["locationPath"] = " › ".join(names)
                actor["jurisdiction"] = getattr(loc.jurisdiction, "display_name", "") if _has(loc, "jurisdiction") else ""
                actor["armisticeZone"] = bool(getattr(loc, "armistice_zone", False))
            if _has(ast, "tracked_contract"):
                tc = ast.tracked_contract
                if _has(tc, "details"):
                    cd = tc.details
                    ends_ms = int(getattr(cd, "ends_at_unix_ms", 0) or 0)
                    eta_sec = max(0, int((ends_ms - now_ms) / 1000)) if ends_ms > 0 else 0
                    obj_text = getattr(cd.current_objective, "text", "") if _has(cd, "current_objective") else ""
                    contract_cache = {
                        "title": getattr(cd, "title", "") or "",
                        "objective": obj_text,
                        "completed": int(getattr(cd, "objectives_completed", 0) or 0),
                        "total": int(getattr(cd, "objectives_total", 0) or 0),
                        "endsAtMs": ends_ms,
                        "etaSec": eta_sec,
                    }
                    if last_contract is not None:
                        last_contract.clear()
                        last_contract.update(contract_cache)
                if last_contract:
                    ends_ms = int(last_contract.get("endsAtMs", 0) or 0)
                    actor["contractTitle"] = str(last_contract.get("title", ""))
                    actor["contractObjective"] = str(last_contract.get("objective", ""))
                    actor["contractCompleted"] = int(last_contract.get("completed", 0))
                    actor["contractTotal"] = int(last_contract.get("total", 0))
                    actor["contractEtaSec"] = max(0, int((ends_ms - now_ms) / 1000)) if ends_ms > 0 else 0

    return {
        "type": "telemetry",
        "ts": now_ms,
        "annunciators": annun,
        "vehicle": vehicle,
        "weapons": weapons,
        "powerGrid": power_grid,
        "actor": actor,
    }


def load_generated_stubs() -> tuple[Any, Any]:
    """Import compiled `api_pb2` & `api_pb2_grpc` from `bridge/proto/generated/`."""
    if str(PROTO_OUT_DIR) not in sys.path:
        sys.path.insert(0, str(PROTO_OUT_DIR))
    try:
        from sc.game.telemetry.v1 import api_pb2, api_pb2_grpc  # type: ignore[import-not-found]
    except ImportError as exc:
        raise RuntimeError(
            f"Compiled gRPC stubs not found in {PROTO_OUT_DIR}. "
            "Run scripts/compile_proto.bat (Windows) or compile sc/game/telemetry/v1/{api,types}.proto first."
        ) from exc
    return api_pb2, api_pb2_grpc


class StarCitizenGrpcSource:
    """Live telemetry & action bridge against Star Citizen 127.0.0.1:2942."""

    def __init__(self, config: GrpcConfig) -> None:
        self.config = config
        self._lock = threading.Lock()
        self._stop = threading.Event()
        self._thread: threading.Thread | None = None
        self._channel: Any = None
        self._stub: Any = None
        self._api_pb2: Any = None
        self._actions: list[dict[str, Any]] = []
        self._available_names: set[str] = set()
        self._holdable_names: set[str] = set()
        self._last_contract: dict[str, Any] = {}
        self._latest_frame: dict[str, Any] | None = None
        self._last_actions_refresh: float = 0.0
        self._last_qt_diag: tuple[Any, ...] | None = None
        self._last_veh_diag: tuple[Any, ...] | None = None
        self._logged_vitals_once: bool = False

    @property
    def capabilities(self) -> dict[str, bool]:
        return {
            "writeActions": True,
            "holdableActions": True,
            "powerBoolState": True,
            "powerGridControl": False,  # Official v1 proto exposes bool switches only
        }

    @property
    def actions(self) -> list[dict[str, Any]]:
        with self._lock:
            return list(self._actions)

    def ensure_ready(self) -> None:
        if not self.config.passphrase:
            raise RuntimeError(
                "Missing --passphrase. Enable Game Telemetry inside Star Citizen "
                "(Options -> Comms, FOIP, VR & Head Tracking) and pass the passphrase."
            )
        import grpc

        api_pb2, api_pb2_grpc = load_generated_stubs()
        self._api_pb2 = api_pb2
        target = f"{self.config.host}:{self.config.port}"
        if self.config.use_tls:
            self._channel = grpc.secure_channel(target, grpc.ssl_channel_credentials())
        else:
            self._channel = grpc.insecure_channel(target)
        self._stub = api_pb2_grpc.GameTelemetryServiceStub(self._channel)
        self._refresh_actions()
        self._thread = threading.Thread(target=self._stream_loop, daemon=True)
        self._thread.start()

    def _refresh_actions(self) -> None:
        meta = build_auth_metadata(self.config.passphrase)
        resp = self._stub.ListTriggerableActions(
            self._api_pb2.ListTriggerableActionsRequest(),
            metadata=meta,
            timeout=5.0,
        )
        parsed: list[dict[str, Any]] = []
        names: set[str] = set()
        holdable: set[str] = set()
        for act in getattr(resp, "actions", []):
            name = str(getattr(act, "action_name", ""))
            if not name:
                continue
            is_hold = bool(getattr(act, "holdable", False))
            names.add(name)
            if is_hold:
                holdable.add(name)
            parsed.append(
                {
                    "id": name,
                    "label": name,
                    "category": str(getattr(act, "category", "") or "general"),
                    "holdable": is_hold,
                    "enabled": True,
                }
            )
        with self._lock:
            self._actions = parsed
            self._available_names = names
            self._holdable_names = holdable
            self._last_actions_refresh = time.monotonic()
        logger.info("Loaded %d triggerable actions from Star Citizen", len(parsed))

    def _stream_loop(self) -> None:
        meta = build_auth_metadata(self.config.passphrase)
        while not self._stop.is_set():
            try:
                stream = self._stub.TelemetryStream(
                    self._api_pb2.TelemetryStreamRequest(),
                    metadata=meta,
                )
                logger.info("Connected to Star Citizen TelemetryStream at %s:%d", self.config.host, self.config.port)
                for resp in stream:
                    if self._stop.is_set():
                        break
                    mapped = map_proto_frame_to_v2(resp, self._last_contract)
                    self._log_diagnostics(resp, mapped)
                    with self._lock:
                        self._latest_frame = mapped
            except Exception as exc:
                logger.warning("TelemetryStream disconnected (%s). Retrying in 2s...", exc)
                time.sleep(2.0)

    def _log_diagnostics(self, resp: Any, mapped: dict[str, Any]) -> None:
        # Log QT state transitions once per change so live SC quirks are visible without spam
        has_qt = _has(resp, "vehicle") and _has(resp.vehicle, "state") and _has(resp.vehicle.state, "quantum_travel")
        raw_qt_state = int(getattr(resp.vehicle.state.quantum_travel, "state", -1)) if has_qt else -1
        q = mapped["vehicle"]["quantum"]
        qt_sig = (
            has_qt,
            raw_qt_state,
            mapped["vehicle"]["masterMode"],
            mapped["actor"]["operatorMode"],
            q["state"],
            q["destination"],
            int(q["spoolPct"] // 25),
            int(q["calibrationPct"] // 25),
            q["etaSec"] > 0.0,
        )
        if qt_sig != self._last_qt_diag:
            self._last_qt_diag = qt_sig
            logger.info(
                "[QT] has_qt=%s raw_state=%d mapped=%s master=%s op=%s spool=%.1f%% calib=%.1f%% dest=%r eta=%.1fs dist=%.0fm",
                has_qt,
                raw_qt_state,
                q["state"],
                mapped["vehicle"]["masterMode"],
                mapped["actor"]["operatorMode"],
                q["spoolPct"],
                q["calibrationPct"],
                q["destination"],
                q["etaSec"],
                q["remainingDistanceM"],
            )
        has_veh = _has(resp, "vehicle") and _has(resp.vehicle, "state")
        st_diag = resp.vehicle.state if has_veh else None
        pb = mapped["vehicle"]["powerBool"]
        veh_sig = (
            has_veh,
            int(getattr(st_diag, "type", 0) or 0) if st_diag else -1,
            str(getattr(st_diag, "name", "") or "") if st_diag else "",
            str(getattr(st_diag, "class_name", "") or "") if st_diag else "",
            mapped["actor"]["locomotion"],
            pb["powerplants"],
            pb["engines"],
            pb["weapons"],
            pb["shieldGenerators"],
            pb["shieldEmitters"],
        )
        if veh_sig != self._last_veh_diag:
            self._last_veh_diag = veh_sig
            logger.info(
                "[VEH] has=%s type=%d raw_name=%r cls=%r mapped=%r mfr=%r loco=%s pwr=%s eng=%s wpn=%s shld=%s/%s",
                has_veh,
                veh_sig[1],
                veh_sig[2],
                veh_sig[3],
                mapped["vehicle"]["name"],
                mapped["vehicle"]["manufacturer"],
                veh_sig[4],
                pb["powerplants"],
                pb["engines"],
                pb["weapons"],
                pb["shieldGenerators"],
                pb["shieldEmitters"],
            )
        if not self._logged_vitals_once and _has(resp, "actor") and _has(resp.actor, "vitals"):
            self._logged_vitals_once = True
            vt = resp.actor.vitals
            logger.info(
                "[VITALS] hp=%.1f/%.1f o2=%.1f/%.1f hr=%.1f temp=%.1f",
                float(getattr(getattr(vt, "health", None), "current", 0.0) or 0.0),
                float(getattr(getattr(vt, "health", None), "max", 0.0) or 0.0),
                float(getattr(getattr(vt, "oxygen", None), "current", 0.0) or 0.0),
                float(getattr(getattr(vt, "oxygen", None), "max", 0.0) or 0.0),
                float(getattr(vt, "heart_rate", 0.0) or 0.0),
                float(getattr(getattr(vt, "body_temperature", None), "current", 0.0) or 0.0),
            )

    def _resolve_action(self, action_id: str) -> str:
        with self._lock:
            if action_id in self._available_names:
                return action_id
            for candidate in ACTION_CANDIDATES.get(action_id, ()):
                if candidate in self._available_names:
                    return candidate
            should_refresh = (time.monotonic() - self._last_actions_refresh) > 2.0
        if should_refresh and self._stub and self._api_pb2:
            try:
                self._refresh_actions()
            except Exception as exc:
                logger.debug("Action refresh skipped: %s", exc)
            with self._lock:
                if action_id in self._available_names:
                    return action_id
                for candidate in ACTION_CANDIDATES.get(action_id, ()):
                    if candidate in self._available_names:
                        return candidate
        return action_id

    def trigger_action(self, action_id: str, hold_ms: int = 0) -> tuple[bool, str]:
        if not self._stub or not self._api_pb2:
            return False, "grpc_not_connected"
        resolved = self._resolve_action(action_id)
        req_kwargs: dict[str, Any] = {"action_name": resolved}
        if hold_ms > 0 and resolved in self._holdable_names:
            req_kwargs["hold_ms"] = min(int(hold_ms), 10000)
        try:
            resp = self._stub.TriggerGameAction(
                self._api_pb2.TriggerGameActionRequest(**req_kwargs),
                metadata=build_auth_metadata(self.config.passphrase),
                timeout=3.0,
            )
            status = int(getattr(resp, "status", 0))
            msg = str(getattr(resp, "message", "") or "ok")
            return status == 1, f"{resolved}:{msg}"
        except Exception as exc:
            return False, f"grpc_error:{exc}"

    def set_power_bool(self, key: str, value: bool) -> tuple[bool, str]:
        spec = POWER_SETTERS.get(key)
        if spec is None:
            return False, f"unsupported_in_sc_v1:{key}"
        on_action, off_action, toggle_action = spec
        preferred = on_action if value else off_action
        with self._lock:
            has_preferred = preferred in self._available_names
        if has_preferred:
            return self.trigger_action(preferred)
        return self.trigger_action(toggle_action)

    def set_pip(self, pool_id: str, target: int) -> tuple[bool, str]:
        return False, "pip_control_unsupported"

    def step(self, _dt: float) -> dict[str, Any] | None:
        with self._lock:
            return self._latest_frame

    def close(self) -> None:
        self._stop.set()
        if self._channel is not None:
            try:
                self._channel.close()
            except Exception:
                pass
