"""Unit tests for StarDeck Python Bridge v0.2 contract & gRPC auth helper."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

BRIDGE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BRIDGE_DIR))

from grpc_adapter import build_auth_metadata, map_proto_frame_to_v2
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

    def test_map_proto_frame_to_v2_excludes_debug_and_maps_all_sections(self) -> None:
        fake_resp = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Aegis Gladius",
                    class_name="AEGS_Gladius",
                    manufacturer="AEGS",
                    lights_enabled=True,
                    health=0.92,
                    doors=SimpleNamespace(open_state=2, lock_state=2),
                    annunciators=SimpleNamespace(
                        pwr=1, wpn=1, thr=1, shld=1, cool=1, qdrv=1, radr=1, prox=2, hit=2, misl=5
                    ),
                    master_mode=SimpleNamespace(mode=2, spooled=True),
                    power=SimpleNamespace(
                        powerplants=True, engines=True, weapons=True, coolers=False,
                        life_support=True, gravity_generators=True, sensors=True,
                        shield_generators=True, shield_emitters=True,
                    ),
                    shields=SimpleNamespace(level=0.88, faces=[0.95, 0.85, 0.82, 0.90]),
                    quantum_travel=SimpleNamespace(
                        state=4, spool_ratio=1.0, calibration_ratio=1.0,
                        destination=SimpleNamespace(display_name="Area18"),
                        eta_seconds=14.2, remaining_distance_m=3200000000.0,
                    ),
                    flight=SimpleNamespace(
                        state=SimpleNamespace(gear=3, vtol=1),
                        settings=SimpleNamespace(
                            ifcs_coupled=SimpleNamespace(active=True),
                            ifcs_esp=SimpleNamespace(active=True),
                            ifcs_g_safe=SimpleNamespace(active=True),
                            ifcs_cruise_mode=SimpleNamespace(active=False),
                            ifcs_speed_limiter=SimpleNamespace(active=True),
                            ifcs_proximity_assist=SimpleNamespace(active=False),
                            flight_light_amplification=True,
                        ),
                        instruments=SimpleNamespace(
                            speed=210.5, altitude=1500.0, radar_altitude=320.0,
                            vertical_speed_indicator=8.4, heading=182.0,
                            atmospheric_density=0.72, hydrogen_fuel=0.81, quantum_fuel=0.64,
                            g_meter=SimpleNamespace(current=2.3, max=6.1),
                            boost=SimpleNamespace(engaged=False, output=0.0, reserves=0.55, critical=False),
                        ),
                    ),
                )
            ),
            weapons=SimpleNamespace(
                preset_name="All Guns",
                settings=SimpleNamespace(gimbals_locked=True),
                weapons=[
                    SimpleNamespace(ready_to_fire=True),
                    SimpleNamespace(ready_to_fire=True),
                    SimpleNamespace(ready_to_fire=False),
                ],
                countermeasures=[
                    SimpleNamespace(type=1, amount=44),
                    SimpleNamespace(type=2, amount=4),
                ],
            ),
            actor=SimpleNamespace(
                vitals=SimpleNamespace(
                    health=SimpleNamespace(current=98.0, max=100.0),
                    oxygen=SimpleNamespace(current=95.0, max=100.0),
                    hunger=SimpleNamespace(current=70.0, max=100.0),
                    thirst=SimpleNamespace(current=50.0, max=100.0),
                    body_temperature=SimpleNamespace(current=36.8),
                    heart_rate=76.0, gravity=1.0, pressure=1.0, intoxication_level=0,
                ),
                environment=SimpleNamespace(
                    external_temperature=28.0, ambient_radiation_rate=0.03, breathable_atmosphere=True
                ),
                state=SimpleNamespace(
                    player_name="Natsuho", locomotion=3, crew_role=1, operator_mode=2,
                    crime_stat=0, uec_balance=990000,
                    location=SimpleNamespace(
                        hierarchy=[SimpleNamespace(display_name="Stanton"), SimpleNamespace(display_name="ArcCorp")],
                        jurisdiction=SimpleNamespace(display_name="ArcCorp"),
                        armistice_zone=True,
                    ),
                    tracked_contract=SimpleNamespace(
                        details=SimpleNamespace(
                            title="Bounty", current_objective=SimpleNamespace(text="Eliminate target"),
                            objectives_completed=1, objectives_total=2, ends_at_unix_ms=0,
                        )
                    ),
                ),
            ),
            # Pretend GameDebugInfo exists — mapper must ignore it
            game=SimpleNamespace(debug=SimpleNamespace(fps=99.0)),
        )

        cache: dict[str, object] = {}
        out = map_proto_frame_to_v2(fake_resp, cache)
        self.assertNotIn("debug", out)
        self.assertEqual(out["vehicle"]["name"], "Aegis Gladius")
        self.assertEqual(out["vehicle"]["gearState"], "DEPLOYED")
        self.assertEqual(out["annunciators"]["misl"], "MAJOR_FLASHING")
        self.assertFalse(out["vehicle"]["powerBool"]["coolers"])
        self.assertEqual(out["vehicle"]["quantum"]["destination"], "Area18")
        self.assertEqual(out["vehicle"]["shields"]["facesPct"], [95.0, 85.0, 82.0, 90.0])
        self.assertEqual(out["weapons"]["readyCount"], 2)
        self.assertEqual(out["weapons"]["decoyCount"], 44)
        self.assertEqual(out["actor"]["locationPath"], "Stanton › ArcCorp")
        self.assertEqual(out["actor"]["contractTitle"], "Bounty")
        # Subsequent frame without contract.details should reuse cached contract
        fake_resp.actor.state.tracked_contract = SimpleNamespace(details=None)
        out2 = map_proto_frame_to_v2(fake_resp, cache)
        self.assertEqual(out2["actor"]["contractTitle"], "Bounty")

    def test_verified_sc_action_names_and_power_setters(self) -> None:
        from grpc_adapter import ACTION_CANDIDATES, StarCitizenGrpcSource, GrpcConfig

        self.assertEqual(ACTION_CANDIDATES["toggle_nv"], ("v_light_amplification_toggle",))
        self.assertEqual(ACTION_CANDIDATES["toggle_vtol"], ("v_vtol_toggle",))
        self.assertEqual(ACTION_CANDIDATES["toggle_coupled"], ("v_ifcs_vector_decoupling_toggle",))
        self.assertEqual(ACTION_CANDIDATES["toggle_g_safe"], ("v_ifcs_toggle_gforce_safety",))
        self.assertEqual(ACTION_CANDIDATES["toggle_speed_limiter"], ("v_ifcs_speed_limiter_toggle",))
        self.assertEqual(ACTION_CANDIDATES["toggle_proximity"], ("v_ifcs_proximity_assist_toggle",))
        self.assertEqual(ACTION_CANDIDATES["power:powerplants"], ("v_power_toggle",))

        src = StarCitizenGrpcSource(GrpcConfig(passphrase="test"))
        src._available_names = {
            "v_power_set_on",
            "v_power_set_off",
            "v_power_set_shields_on",
            "v_power_set_shields_off",
        }
        called: list[str] = []
        src.trigger_action = lambda action_id, hold_ms=0: (called.append(action_id) or True, "ok")  # type: ignore[method-assign]

        ok_on, _ = src.set_power_bool("powerplants", True)
        ok_off, _ = src.set_power_bool("powerplants", False)
        ok_shld, _ = src.set_power_bool("shieldGenerators", True)
        ok_cool, msg_cool = src.set_power_bool("coolers", False)
        self.assertTrue(ok_on and ok_off and ok_shld)
        self.assertEqual(called, ["v_power_set_on", "v_power_set_off", "v_power_set_shields_on"])
        self.assertFalse(ok_cool)
        self.assertIn("unsupported_in_sc_v1", msg_cool)

    def test_qt_spool_ratio_promotes_off_to_aligning(self) -> None:
        from grpc_adapter import map_proto_frame_to_v2

        nav_off_spooling = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    master_mode=SimpleNamespace(mode=1, spooled=True),
                    quantum_travel=SimpleNamespace(state=1, spool_ratio=0.45, calibration_ratio=0.0),
                )
            )
        )
        self.assertEqual(map_proto_frame_to_v2(nav_off_spooling, {})["vehicle"]["quantum"]["state"], "ALIGNING")

        scm_off_residual = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    master_mode=SimpleNamespace(mode=2, spooled=True),
                    quantum_travel=SimpleNamespace(state=1, spool_ratio=0.45, calibration_ratio=0.0),
                )
            )
        )
        self.assertEqual(map_proto_frame_to_v2(scm_off_residual, {})["vehicle"]["quantum"]["state"], "OFF")

        nav_idle_calibrating = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    master_mode=SimpleNamespace(mode=1, spooled=True),
                    quantum_travel=SimpleNamespace(state=2, spool_ratio=1.0, calibration_ratio=0.5),
                )
            )
        )
        self.assertEqual(map_proto_frame_to_v2(nav_idle_calibrating, {})["vehicle"]["quantum"]["state"], "ALIGNING")

        nav_idle_ready = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    master_mode=SimpleNamespace(mode=1, spooled=True),
                    quantum_travel=SimpleNamespace(state=2, spool_ratio=1.0, calibration_ratio=0.0),
                )
            )
        )
        self.assertEqual(map_proto_frame_to_v2(nav_idle_ready, {})["vehicle"]["quantum"]["state"], "IDLE")

        # Live SC keeps raw_state=2 (IDLE) even after spool=100% and calib=100% (locked, ready to jump)
        nav_idle_locked = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    master_mode=SimpleNamespace(mode=1, spooled=True),
                    quantum_travel=SimpleNamespace(state=2, spool_ratio=1.0, calibration_ratio=1.0),
                )
            )
        )
        self.assertEqual(map_proto_frame_to_v2(nav_idle_locked, {})["vehicle"]["quantum"]["state"], "ALIGNING")

        nav_idle_with_dest = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    master_mode=SimpleNamespace(mode=1, spooled=True),
                    quantum_travel=SimpleNamespace(
                        state=2, spool_ratio=1.0, calibration_ratio=0.0,
                        destination=SimpleNamespace(display_name="Hurston"),
                    ),
                )
            )
        )
        self.assertEqual(map_proto_frame_to_v2(nav_idle_with_dest, {})["vehicle"]["quantum"]["state"], "ALIGNING")

    def test_radar_altitude_flt_max_clamps_to_zero(self) -> None:
        from grpc_adapter import ALT_OUT_OF_RANGE_SENTINEL, OUT_OF_RANGE_SENTINEL, map_proto_frame_to_v2

        fake_resp = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    flight=SimpleNamespace(
                        instruments=SimpleNamespace(
                            altitude=float("inf"),
                            radar_altitude=3.4028235e38,
                        )
                    ),
                )
            )
        )
        out = map_proto_frame_to_v2(fake_resp, {})
        self.assertEqual(out["vehicle"]["flight"]["altitudeM"], ALT_OUT_OF_RANGE_SENTINEL)
        self.assertEqual(out["vehicle"]["flight"]["radarAltitudeM"], OUT_OF_RANGE_SENTINEL)

        # Genuine 0m at sea level / landed remains 0.0 (not out-of-range)
        landed_resp = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Test Ship",
                    flight=SimpleNamespace(
                        instruments=SimpleNamespace(altitude=0.0, radar_altitude=0.0)
                    ),
                )
            )
        )
        out_landed = map_proto_frame_to_v2(landed_resp, {})
        self.assertEqual(out_landed["vehicle"]["flight"]["altitudeM"], 0.0)
        self.assertEqual(out_landed["vehicle"]["flight"]["radarAltitudeM"], 0.0)

    def test_v03_new_fields_and_action_mappings(self) -> None:
        from grpc_adapter import ACTION_CANDIDATES, map_proto_frame_to_v2

        for key, expected in (
            ("toggle_transform", ("v_transform_cycle",)),
            ("toggle_advanced_hud", ("v_flight_advanced_hud_toggle",)),
            ("atc_loading_area", ("v_atc_loading_area_request",)),
            ("toggle_lead_lag", ("v_weapon_pip_toggle_lead_lag",)),
            ("unlock_ports", ("v_unlock_all_ports",)),
            ("enter_turret_1", ("v_enter_remote_turret_1",)),
            ("speed_limiter_up", ("v_ifcs_speed_limiter_up",)),
            ("speed_limiter_down", ("v_ifcs_speed_limiter_down",)),
            ("set_mode_mining", ("v_set_mining_mode",)),
            ("set_mode_salvage", ("v_set_salvage_mode",)),
        ):
            self.assertEqual(ACTION_CANDIDATES[key], expected)

        resp = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(
                    name="Vulture",
                    flight=SimpleNamespace(
                        state=SimpleNamespace(gear=1, vtol=1, transformation=3, is_landed=True),
                        settings=SimpleNamespace(
                            advanced_hud_enabled_scm=True,
                            advanced_hud_enabled_nav=False,
                            ifcs_gravity_compensation=SimpleNamespace(active=True),
                            ifcs_wind_compensation=SimpleNamespace(active=False),
                            ifcs_stability=SimpleNamespace(active=True),
                        ),
                    ),
                )
            ),
            weapons=SimpleNamespace(
                preset_name="Mining Group",
                settings=SimpleNamespace(
                    gimbals_locked=False,
                    staggered_fire=True,
                    use_lag_pips=True,
                    use_single_pips=False,
                    use_fading_pips=True,
                    precision_lines=True,
                    magnified_ui=False,
                ),
                weapons=[
                    SimpleNamespace(name="Abrade #1", is_powered=True, ready_to_fire=True, contained_in_preset=True),
                ],
                countermeasures=[],
            ),
        )
        out = map_proto_frame_to_v2(resp, {})
        self.assertEqual(out["vehicle"]["transformState"], "DEPLOYED")
        self.assertTrue(out["vehicle"]["isLanded"])
        self.assertTrue(out["vehicle"]["ifcs"]["advancedHudScm"])
        self.assertTrue(out["weapons"]["staggeredFire"])
        self.assertTrue(out["weapons"]["useLagPips"])
        self.assertEqual(len(out["weapons"]["items"]), 1)
        self.assertEqual(out["weapons"]["items"][0]["name"], "Abrade #1")

    def test_mining_and_salvage_22_verified_actions(self) -> None:
        from grpc_adapter import ACTION_CANDIDATES

        expected = {
            # Mining (6)
            "mining_laser_type": "v_toggle_mining_laser_type",
            "mining_consumable_1": "v_mining_use_consumable1",
            "mining_consumable_2": "v_mining_use_consumable2",
            "mining_consumable_3": "v_mining_use_consumable3",
            "mining_perm_modifier": "v_mining_use_permanent_modifier",
            "mining_jettison_volatile": "v_jettison_volatile_cargo",
            # Salvage (16)
            "salvage_gimbal_mode": "v_salvage_toggle_gimbal_mode",
            "salvage_gimbal_reset": "v_salvage_reset_gimbal",
            "salvage_spacing_inc": "v_salvage_increase_beam_spacing",
            "salvage_spacing_dec": "v_salvage_decrease_beam_spacing",
            "salvage_spacing_axis": "v_salvage_toggle_beam_spacing_axis",
            "salvage_focus_all": "v_salvage_focus_all_heads",
            "salvage_focus_left": "v_salvage_focus_left",
            "salvage_focus_right": "v_salvage_focus_right",
            "salvage_focus_fracture": "v_salvage_focus_fracture",
            "salvage_focus_disintegrate": "v_salvage_focus_disintegrate",
            "salvage_mod_focused": "v_salvage_cycle_modifiers_focused",
            "salvage_mod_left": "v_salvage_cycle_modifiers_left",
            "salvage_mod_right": "v_salvage_cycle_modifiers_right",
            "salvage_mod_structural": "v_salvage_cycle_modifiers_structural",
            "salvage_tractor_inc": "tractor_beam_vehicle_increase_distance",
            "salvage_tractor_dec": "tractor_beam_vehicle_decrease_distance",
        }
        self.assertEqual(len(expected), 22)
        for action_id, sc_name in expected.items():
            self.assertEqual(ACTION_CANDIDATES[action_id], (sc_name,))
            res = handle_client_command(
                self.source,
                {"type": "trigger_action", "reqId": f"w-{action_id}", "actionId": action_id},
            )
            self.assertTrue(res["ok"], f"mock action failed: {action_id}")

    def test_gui_config_store_excludes_secrets_and_clamps_ports(self) -> None:
        import tempfile
        from gui_app import ConfigStore

        with tempfile.TemporaryDirectory() as tmp:
            store = ConfigStore(Path(tmp) / "config.json")
            saved = store.save(
                {
                    "mode": "grpc",
                    "bridgePort": 999999,
                    "scPort": 2942,
                    "passphrase": "secret-should-not-persist",
                    "hz": 50,
                    "autoStart": True,
                }
            )
            raw_text = store.path.read_text(encoding="utf-8")
            self.assertNotIn("secret-should-not-persist", raw_text)
            self.assertNotIn("passphrase", raw_text)
            self.assertEqual(saved["bridgePort"], 29430)
            self.assertEqual(saved["scPort"], 2942)
            self.assertEqual(saved["hz"], 20)
            loaded = store.load()
            self.assertTrue(loaded["autoStart"])

    def test_windows_dwm_helper_noop_on_non_windows(self) -> None:
        from gui_app import apply_windows_dwm_style

        if sys.platform != "win32":
            self.assertFalse(apply_windows_dwm_style(object()))

    def test_desktop_api_has_saved_passphrase_reflects_persistence(self) -> None:
        import tempfile
        from gui_app import ConfigStore, DesktopApi, RingLogHandler

        class FailingCredStore:
            @staticmethod
            def available() -> bool:
                return False

            def load(self) -> str:
                return ""

            def save(self, secret: str) -> tuple[bool, str]:
                return False, "keyring_unavailable:test"

            def clear(self) -> tuple[bool, str]:
                return True, "cleared"

        class DummyController:
            def status_snapshot(self, sc_host: str, sc_port: int, bridge_port: int) -> dict[str, object]:
                return {"running": False, "mode": "grpc", "scPort": sc_port, "bridgePort": bridge_port}

        with tempfile.TemporaryDirectory() as tmp:
            api = DesktopApi(ConfigStore(Path(tmp) / "cfg.json"), FailingCredStore(), DummyController(), RingLogHandler())  # type: ignore[arg-type]
            res = api.save_settings({"passphrase": "alpha-bravo-charlie", "rememberPassphrase": True})
            self.assertEqual(res["credStatus"], "keyring_unavailable")
            self.assertFalse(res["state"]["hasSavedPassphrase"])

    def test_ground_vehicle_name_fallback_and_loc_keys(self) -> None:
        resp_cls_only = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(name="   ", class_name="GRIN_ROC", manufacturer="", type=2)
            )
        )
        out1 = map_proto_frame_to_v2(resp_cls_only, {})
        self.assertEqual(out1["vehicle"]["name"], "GRIN ROC")
        self.assertEqual(out1["vehicle"]["manufacturer"], "GRIN")

        resp_at_key = SimpleNamespace(
            vehicle=SimpleNamespace(
                state=SimpleNamespace(name="@vehicle_Name_ROC", class_name="RSI_Ursa_Rover", manufacturer="@mfr_RSI", type=2)
            )
        )
        out2 = map_proto_frame_to_v2(resp_at_key, {})
        self.assertEqual(out2["vehicle"]["name"], "RSI Ursa Rover")
        self.assertEqual(out2["vehicle"]["manufacturer"], "RSI")


if __name__ == "__main__":
    unittest.main()
