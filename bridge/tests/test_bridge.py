"""Unit tests for StarDeck Python Bridge v0.2 contract & gRPC auth helper."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

BRIDGE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BRIDGE_DIR))

from grpc_adapter import build_auth_metadata
from mock_source import MockTelemetrySource
from server import build_hello_message, handle_client_command


class TestBridgeV2Contract(unittest.TestCase):
    def setUp(self) -> None:
        self.source = MockTelemetrySource()

    def test_grpc_auth_metadata_bearer_case(self) -> None:
        meta = build_auth_metadata("secret-123")
        self.assertEqual(meta, [("authorization", "Bearer secret-123")])

    def test_hello_matches_v2_contract(self) -> None:
        hello = build_hello_message("mock", self.source, 10)
        self.assertEqual(hello["protocolVersion"], "0.2")
        self.assertTrue(hello["capabilities"]["powerBoolState"])
        self.assertTrue(hello["capabilities"]["holdableActions"])
        ping_act = next(a for a in hello["actions"] if a["id"] == "v_invoke_ping")
        self.assertTrue(ping_act["holdable"])

    def test_telemetry_contains_sc_v1_sections_without_perf_debug(self) -> None:
        frame = self.source.step(0.05)
        self.assertNotIn("debug", frame)
        self.assertEqual(len(frame["annunciators"]), 10)
        self.assertIn("radarAltitudeM", frame["vehicle"]["flight"])
        self.assertIn("vsiMps", frame["vehicle"]["flight"])
        self.assertIn("headingDeg", frame["vehicle"]["flight"])
        self.assertIn("destination", frame["vehicle"]["quantum"])
        self.assertEqual(len(frame["vehicle"]["shields"]["facesPct"]), 4)
        self.assertEqual(len(frame["vehicle"]["powerBool"]), 9)
        self.assertEqual(frame["weapons"]["decoyCount"], 48)
        self.assertIn("uecBalance", frame["actor"])

    def test_power_bool_and_power_grid(self) -> None:
        res = handle_client_command(
            self.source,
            {"type": "set_power_bool", "reqId": "p1", "key": "coolers", "value": False},
        )
        self.assertTrue(res["ok"])
        frame = self.source.step(0.05)
        self.assertEqual(frame["annunciators"]["cool"], "MINOR_FLASHING")

        # Default Sabre budget=16, used=14 -> +2 allowed
        ok = handle_client_command(
            self.source, {"type": "set_pip", "reqId": "p2", "poolId": "shields", "target": 6}
        )
        self.assertTrue(ok["ok"])
        over = handle_client_command(
            self.source, {"type": "set_pip", "reqId": "p3", "poolId": "weapons", "target": 4}
        )
        self.assertFalse(over["ok"])
        self.assertEqual(over["message"], "budget_exceeded")

    def test_gear_transition_and_locomotion_and_missile(self) -> None:
        g = handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "g1", "actionId": "toggle_gear"}
        )
        self.assertTrue(g["ok"])
        self.assertEqual(self.source.gear_state, "DEPLOYING")
        self.source.step(1.5)
        self.assertEqual(self.source.gear_state, "DEPLOYED")

        m = handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "m1", "actionId": "toggle_missile"}
        )
        self.assertTrue(m["ok"])
        self.assertEqual(self.source.step(0.05)["annunciators"]["misl"], "MAJOR_FLASHING")

        loc = handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "l1", "actionId": "toggle_locomotion"}
        )
        self.assertTrue(loc["ok"])
        self.assertEqual(self.source.locomotion, "ON_FOOT")

        ping = handle_client_command(
            self.source, {"type": "trigger_action", "reqId": "pg", "actionId": "v_invoke_ping", "holdMs": 500}
        )
        self.assertTrue(ping["ok"])
        self.assertIn("hold_ms=500", ping["message"])


if __name__ == "__main__":
    unittest.main()
