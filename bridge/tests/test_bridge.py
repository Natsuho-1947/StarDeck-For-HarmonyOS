"""Unit tests for StarDeck Python Bridge mock simulation & command contract."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

BRIDGE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BRIDGE_DIR))

from mock_source import MockTelemetrySource
from server import build_hello_message, handle_client_command


class TestBridgeContract(unittest.TestCase):
    def setUp(self) -> None:
        self.source = MockTelemetrySource()

    def test_hello_payload_matches_contract(self) -> None:
        hello = build_hello_message("mock", self.source, 10)
        self.assertEqual(hello["type"], "hello")
        self.assertEqual(hello["protocolVersion"], "0.1")
        self.assertEqual(hello["streamHz"], 10)
        self.assertTrue(hello["capabilities"]["directPipControl"])
        self.assertTrue(any(a["id"] == "cycle_ship" for a in hello["actions"]))

    def test_telemetry_frame_has_dynamic_subsystems_and_armor(self) -> None:
        frame = self.source.step(0.05)
        self.assertEqual(frame["type"], "telemetry")
        self.assertIn("armorPct", frame["defense"])
        self.assertIn("shieldPct", frame["defense"])
        pool_ids = [p["id"] for p in frame["power"]["pool"]]
        for expected in ("weapons", "shields", "thrusters", "coolers", "radar", "quantum"):
            self.assertIn(expected, pool_ids)

    def test_cycle_ship_changes_budget_and_pool_sizes(self) -> None:
        first_ship = self.source.ship_name
        # Sabre -> Cutlass Black
        r1 = handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "s1", "actionId": "cycle_ship"}
        )
        self.assertTrue(r1["ok"])
        self.assertNotEqual(self.source.ship_name, first_ship)
        self.assertIn("life_support", [p.id for p in self.source.pools])

        # Cutlass Black -> Polaris (12 shield pips!)
        handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "s2", "actionId": "cycle_ship"}
        )
        shields = next(p for p in self.source.pools if p.id == "shields")
        self.assertEqual(shields.max_pips, 12)
        self.assertEqual(self.source.total_budget, 32)

    def test_set_pip_enforces_budget_and_shield_offline(self) -> None:
        # Sabre: budget=14, current sum=12 -> shields can rise from 3 to 5 immediately
        ok_first = handle_client_command(
            self.source, {"type": "set_pip", "reqId": "r0", "poolId": "shields", "target": 5}
        )
        self.assertTrue(ok_first["ok"])

        # Now sum=14 (full) -> increasing weapons from 2 to 3 exceeds budget
        over = handle_client_command(
            self.source, {"type": "set_pip", "reqId": "r1", "poolId": "weapons", "target": 3}
        )
        self.assertFalse(over["ok"])
        self.assertEqual(over["message"], "budget_exceeded")

        # Free 1 pip from weapons (2->1), then shields can rise (5->6)
        free = handle_client_command(
            self.source, {"type": "set_pip", "reqId": "r2", "poolId": "weapons", "target": 1}
        )
        self.assertTrue(free["ok"])
        ok = handle_client_command(
            self.source, {"type": "set_pip", "reqId": "r3", "poolId": "shields", "target": 6}
        )
        self.assertTrue(ok["ok"])

        # Dropping shields below baseRequired (2) sets shieldState OFFLINE
        drop = handle_client_command(
            self.source, {"type": "set_pip", "reqId": "r4", "poolId": "shields", "target": 1}
        )
        self.assertTrue(drop["ok"])
        frame = self.source.step(0.05)
        self.assertEqual(frame["defense"]["shieldState"], "OFFLINE")

    def test_actions_and_ping(self) -> None:
        res_gear = handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "a1", "actionId": "toggle_landing_gear"}
        )
        self.assertTrue(res_gear["ok"])
        self.assertTrue(self.source.landing_gear_down)

        res_bad = handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "a2", "actionId": "auto_aim"}
        )
        self.assertFalse(res_bad["ok"])
        self.assertEqual(res_bad["message"], "unknown_action")

        pong = handle_client_command(self.source, {"type": "ping", "clientTs": 12345})
        self.assertEqual(pong["type"], "pong")
        self.assertEqual(pong["clientTs"], 12345)


if __name__ == "__main__":
    unittest.main()
