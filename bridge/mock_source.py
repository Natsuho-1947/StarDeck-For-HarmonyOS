"""Simulated Star Citizen telemetry source for macOS / offline DevEco testing."""

from __future__ import annotations

import math
import time
from dataclasses import dataclass, field
from typing import Any

VALID_MODES = ("ON_FOOT", "FLIGHT", "ENGINEERING", "MINING", "SALVAGE", "SCANNING")

MOCK_ACTIONS: list[dict[str, Any]] = [
    {"id": "toggle_landing_gear", "label": "起落架", "group": "flight", "enabled": True},
    {"id": "toggle_lights", "label": "外灯", "group": "flight", "enabled": True},
    {"id": "toggle_coupled", "label": "耦合模式", "group": "flight", "enabled": True},
    {"id": "toggle_master_mode", "label": "SCM / NAV", "group": "flight", "enabled": True},
    {"id": "toggle_qt", "label": "量子跃迁", "group": "flight", "enabled": True},
    {"id": "cycle_ship", "label": "切换测试船", "group": "debug", "enabled": True},
    {"id": "cycle_mode", "label": "切换场景", "group": "debug", "enabled": True},
    {"id": "simulate_hit", "label": "模拟受击", "group": "engineering", "enabled": True},
    {"id": "repair_fuse", "label": "复位保险丝", "group": "engineering", "enabled": True},
]


@dataclass
class PipPool:
    id: str
    label: str
    current: int
    base_required: int
    max_pips: int
    temp_pct: float = 34.0
    health_pct: float = 100.0

    @property
    def powered(self) -> bool:
        return self.current >= self.base_required

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "label": self.label,
            "current": self.current,
            "baseRequired": self.base_required,
            "max": self.max_pips,
            "tempPct": round(self.temp_pct, 1),
            "healthPct": round(self.health_pct, 1),
            "powered": self.powered,
        }


def _build_ship_presets() -> list[dict[str, Any]]:
    return [
        {
            "name": "Aegis Sabre",
            "manufacturer": "AEGS",
            "callsign": "UEE-042",
            "total_budget": 14,
            "fuses_total": 3,
            "scm_base": 230.0,
            "pools": [
                PipPool(id="weapons", label="武器", current=2, base_required=1, max_pips=4, temp_pct=31.0),
                PipPool(id="shields", label="护盾", current=3, base_required=2, max_pips=6, temp_pct=39.0),
                PipPool(id="thrusters", label="推进", current=3, base_required=1, max_pips=4, temp_pct=38.0),
                PipPool(id="coolers", label="冷却器", current=2, base_required=1, max_pips=3, temp_pct=29.0),
                PipPool(id="radar", label="雷达", current=1, base_required=1, max_pips=2, temp_pct=26.0),
                PipPool(id="quantum", label="量子引擎", current=1, base_required=1, max_pips=3, temp_pct=24.0),
            ],
        },
        {
            "name": "Drake Cutlass Black",
            "manufacturer": "DRAK",
            "callsign": "OUT-219",
            "total_budget": 18,
            "fuses_total": 4,
            "scm_base": 195.0,
            "pools": [
                PipPool(id="weapons", label="武器", current=3, base_required=1, max_pips=5, temp_pct=35.0),
                PipPool(id="shields", label="护盾", current=4, base_required=2, max_pips=5, temp_pct=44.0),
                PipPool(id="thrusters", label="推进", current=3, base_required=1, max_pips=5, temp_pct=41.0),
                PipPool(id="coolers", label="冷却器", current=2, base_required=1, max_pips=4, temp_pct=30.0),
                PipPool(id="radar", label="雷达", current=1, base_required=1, max_pips=2, temp_pct=27.0),
                PipPool(id="life_support", label="生命维持", current=2, base_required=1, max_pips=3, temp_pct=25.0),
                PipPool(id="quantum", label="量子引擎", current=1, base_required=1, max_pips=4, temp_pct=24.0),
            ],
        },
        {
            "name": "RSI Polaris",
            "manufacturer": "RSI",
            "callsign": "CAP-007",
            "total_budget": 32,
            "fuses_total": 8,
            "scm_base": 152.0,
            "pools": [
                PipPool(id="weapons", label="武器", current=6, base_required=2, max_pips=10, temp_pct=38.0),
                PipPool(id="shields", label="护盾", current=8, base_required=3, max_pips=12, temp_pct=49.0),
                PipPool(id="thrusters", label="推进", current=5, base_required=2, max_pips=8, temp_pct=42.0),
                PipPool(id="coolers", label="冷却器", current=4, base_required=2, max_pips=6, temp_pct=32.0),
                PipPool(id="radar", label="雷达", current=2, base_required=1, max_pips=4, temp_pct=28.0),
                PipPool(id="life_support", label="生命维持", current=2, base_required=1, max_pips=4, temp_pct=26.0),
                PipPool(id="quantum", label="量子引擎", current=2, base_required=1, max_pips=6, temp_pct=24.0),
                PipPool(id="gravity", label="重力发生器", current=1, base_required=1, max_pips=3, temp_pct=22.0),
            ],
        },
    ]


@dataclass
class MockTelemetrySource:
    """Generates realistic 20 Hz ship telemetry with dynamic multi-ship Power Pips."""

    mode: str = "FLIGHT"
    ship_index: int = 0
    total_budget: int = 14
    landing_gear_down: bool = False
    lights_on: bool = True
    coupled: bool = True
    master_mode: str = "SCM"
    qt_active: bool = False
    qt_countdown_sec: float = 0.0
    hydrogen_pct: float = 86.4
    quantum_pct: float = 72.8
    shield_pct: float = 92.0
    armor_pct: float = 96.5
    hull_pct: float = 100.0
    fuses_ok: int = 3
    fuses_total: int = 3
    ship_name: str = "Aegis Sabre"
    ship_manufacturer: str = "AEGS"
    ship_callsign: str = "UEE-042"
    scm_base: float = 230.0
    _t: float = 0.0
    pools: list[PipPool] = field(default_factory=list)

    def __post_init__(self) -> None:
        if not self.pools:
            self._apply_ship_preset(self.ship_index)

    def _apply_ship_preset(self, index: int) -> None:
        presets = _build_ship_presets()
        preset = presets[index % len(presets)]
        self.ship_index = index % len(presets)
        self.ship_name = preset["name"]
        self.ship_manufacturer = preset["manufacturer"]
        self.ship_callsign = preset["callsign"]
        self.total_budget = preset["total_budget"]
        self.fuses_total = preset["fuses_total"]
        self.fuses_ok = preset["fuses_total"]
        self.scm_base = preset["scm_base"]
        self.pools = preset["pools"]
        self.shield_pct = 94.0
        self.armor_pct = 97.5

    @property
    def capabilities(self) -> dict[str, bool]:
        return {
            "writeActions": True,
            "directPipControl": True,
            "armorTelemetry": True,
        }

    @property
    def actions(self) -> list[dict[str, Any]]:
        return list(MOCK_ACTIONS)

    def _get_pool(self, pool_id: str) -> PipPool | None:
        for pool in self.pools:
            if pool.id == pool_id:
                return pool
        return None

    def set_mode(self, mode: str) -> tuple[bool, str]:
        upper = mode.upper()
        if upper not in VALID_MODES:
            return False, f"invalid_mode:{mode}"
        self.mode = upper
        return True, "ok"

    def set_pip(self, pool_id: str, target: int) -> tuple[bool, str]:
        pool = self._get_pool(pool_id)
        if pool is None:
            return False, "unknown_pool"
        if not isinstance(target, int) or target < 0 or target > pool.max_pips:
            return False, "out_of_range"
        used_other = sum(p.current for p in self.pools if p.id != pool_id)
        if used_other + target > self.total_budget:
            return False, "budget_exceeded"
        pool.current = target
        return True, "ok"

    def trigger_action(self, action_id: str) -> tuple[bool, str]:
        if action_id == "toggle_landing_gear":
            self.landing_gear_down = not self.landing_gear_down
            return True, "ok"
        if action_id == "toggle_lights":
            self.lights_on = not self.lights_on
            return True, "ok"
        if action_id == "toggle_coupled":
            self.coupled = not self.coupled
            return True, "ok"
        if action_id == "toggle_master_mode":
            self.master_mode = "NAV" if self.master_mode == "SCM" else "SCM"
            return True, "ok"
        if action_id == "toggle_qt":
            self.qt_active = not self.qt_active
            self.qt_countdown_sec = 18.0 if self.qt_active else 0.0
            if self.qt_active:
                self.master_mode = "NAV"
            return True, "ok"
        if action_id == "cycle_ship":
            self._apply_ship_preset(self.ship_index + 1)
            return True, f"ship:{self.ship_name}"
        if action_id == "cycle_mode":
            idx = VALID_MODES.index(self.mode)
            self.mode = VALID_MODES[(idx + 1) % len(VALID_MODES)]
            return True, "ok"
        if action_id == "simulate_hit":
            self.shield_pct = max(0.0, self.shield_pct - 24.0)
            if self.shield_pct < 20.0:
                self.armor_pct = max(0.0, self.armor_pct - 6.5)
                if self.fuses_ok > 1:
                    self.fuses_ok -= 1
            return True, "ok"
        if action_id == "repair_fuse":
            self.fuses_ok = self.fuses_total
            self.armor_pct = min(100.0, self.armor_pct + 5.0)
            return True, "ok"
        return False, "unknown_action"

    def step(self, dt: float) -> dict[str, Any]:
        self._t += dt

        shields = self._get_pool("shields")
        thrusters = self._get_pool("thrusters")
        coolers = self._get_pool("coolers")
        life_support = self._get_pool("life_support")
        assert shields and thrusters

        cooling_factor = 1.0 if coolers is None else max(0.5, coolers.current / max(1, coolers.base_required))

        # Shield recharge scales directly with pips allocated above base segment
        shield_regen = 0.0
        if not shields.powered:
            shield_state = "OFFLINE"
            self.shield_pct = max(0.0, self.shield_pct - 3.5 * dt)
        else:
            extra = max(0, shields.current - shields.base_required)
            shield_regen = 1.4 + extra * 1.9
            if self.shield_pct < 99.5:
                self.shield_pct = min(100.0, self.shield_pct + shield_regen * dt)
                shield_state = "CHARGING"
            else:
                shield_state = "ONLINE"
        if self.shield_pct < 35.0 and shields.powered:
            shield_state = "DAMAGED"

        # Dynamic temperatures based on allocation load vs cooler ratio
        for pool in self.pools:
            ratio = pool.current / max(1, pool.max_pips)
            target_temp = (22.0 + ratio * 66.0) / (0.72 + 0.28 * cooling_factor)
            pool.temp_pct += (min(100.0, target_temp) - pool.temp_pct) * min(1.0, dt * 1.4)

        # Quantum travel countdown simulation
        if self.qt_active:
            self.qt_countdown_sec = max(0.0, self.qt_countdown_sec - dt)
            self.quantum_pct = max(0.0, self.quantum_pct - 0.18 * dt)
            if self.qt_countdown_sec <= 0.0:
                self.qt_active = False
        else:
            self.hydrogen_pct = max(5.0, self.hydrogen_pct - 0.015 * dt)

        # Flight speed oscillates realistically with thruster pips
        base_scm = self.scm_base + (thrusters.current - thrusters.base_required) * 12.0
        if self.mode == "ON_FOOT":
            speed_mps = 0.0
        elif self.qt_active:
            speed_mps = 1280.0 + math.sin(self._t * 3.0) * 12.0
        elif self.master_mode == "NAV":
            speed_mps = 680.0 + math.sin(self._t * 0.9) * 35.0
        elif self.landing_gear_down:
            speed_mps = max(0.0, 22.0 + math.sin(self._t * 0.7) * 8.0)
        else:
            speed_mps = max(0.0, base_scm * 0.76 + math.sin(self._t * 1.2) * 28.0)

        altitude_m = max(0.0, 1480.0 + math.sin(self._t * 0.45) * 320.0) if not self.landing_gear_down else 4.0

        used_budget = sum(p.current for p in self.pools)
        alerts: list[str] = []
        if not shields.powered:
            alerts.append("SHIELDS_OFFLINE")
        if coolers is not None and not coolers.powered:
            alerts.append("COOLERS_OFFLINE")
        if life_support is not None and not life_support.powered:
            alerts.append("LIFE_SUPPORT_LOW")
        if any(p.temp_pct >= 75.0 for p in self.pools):
            alerts.append("COMPONENT_TEMP_HIGH")
        if self.fuses_ok < self.fuses_total:
            alerts.append("FUSE_BLOWN")
        if self.armor_pct < 60.0:
            alerts.append("ARMOR_CRITICAL")

        avg_temp = sum(p.temp_pct for p in self.pools) / len(self.pools)

        return {
            "type": "telemetry",
            "ts": int(time.time() * 1000),
            "mode": self.mode,
            "ship": {
                "name": self.ship_name,
                "manufacturer": self.ship_manufacturer,
                "callsign": self.ship_callsign,
            },
            "flight": {
                "speedMps": round(speed_mps, 1),
                "scmMps": round(base_scm, 1),
                "altitudeM": round(altitude_m, 0),
                "hydrogenPct": round(self.hydrogen_pct, 1),
                "quantumPct": round(self.quantum_pct, 1),
                "qtActive": self.qt_active,
                "qtCountdownSec": round(self.qt_countdown_sec, 1),
                "landingGearDown": self.landing_gear_down,
                "lightsOn": self.lights_on,
                "coupled": self.coupled,
                "masterMode": self.master_mode,
            },
            "defense": {
                "shieldPct": round(self.shield_pct, 1),
                "shieldRegenPctPerSec": round(shield_regen, 1),
                "shieldState": shield_state,
                "armorPct": round(self.armor_pct, 1),
                "hullPct": round(self.hull_pct, 1),
            },
            "power": {
                "totalBudget": self.total_budget,
                "usedBudget": used_budget,
                "pool": [p.to_dict() for p in self.pools],
            },
            "engineering": {
                "fusesOk": self.fuses_ok,
                "fusesTotal": self.fuses_total,
                "coolantTempPct": round(avg_temp, 1),
                "powerDrawPct": round((used_budget / max(1, self.total_budget)) * 100.0, 1),
                "alerts": alerts,
            },
            "vitals": {
                "healthPct": 100,
                "oxygenPct": 98 if (life_support is None or life_support.powered) else 64,
                "crimeStat": 0,
            },
        }
