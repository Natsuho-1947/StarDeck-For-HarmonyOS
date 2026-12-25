"""Star Citizen official local gRPC Telemetry API adapter (127.0.0.1:2942).

NOTE:
- CIG embeds compiled Protobuf descriptors inside StarCitizen.exe rather than
  distributing raw `.proto` files in this repository.
- Run locally on your Windows gaming PC after placing extracted/generated
  `*_pb2.py` and `*_pb2_grpc.py` modules into `bridge/proto/` (gitignored).
- This adapter enforces the exact same interface as `MockTelemetrySource`.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass
class GrpcConfig:
    host: str = "127.0.0.1"
    port: int = 2942
    passphrase: str = ""
    use_tls: bool = True


class StarCitizenGrpcSource:
    """Scaffold adapter for live Star Citizen Telemetry API.

    Once `bridge/proto/` contains the compiled gRPC stubs for your installed
    Star Citizen version, wire `TelemetryStream`, `ListTriggerableActions`,
    and `TriggerGameAction` inside `connect()` / `read_frame()` / `trigger_action()`.
    """

    def __init__(self, config: GrpcConfig) -> None:
        self.config = config
        self._actions: list[dict[str, Any]] = []

    @property
    def capabilities(self) -> dict[str, bool]:
        return {
            "writeActions": True,
            "directPipControl": False,  # Flip only after verifying ListTriggerableActions
            "armorTelemetry": True,
        }

    @property
    def actions(self) -> list[dict[str, Any]]:
        return list(self._actions)

    def ensure_ready(self) -> None:
        if not self.config.passphrase:
            raise RuntimeError(
                "Missing --passphrase. Enable Game Telemetry inside Star Citizen "
                "(Options -> Comms, FOIP, VR & Head Tracking) and pass the session passphrase."
            )
        try:
            import grpc  # noqa: F401
        except ImportError as exc:
            raise RuntimeError(
                "grpcio is not installed. Run: pip install -r bridge/requirements.txt"
            ) from exc

        raise NotImplementedError(
            "Live gRPC proto stubs are not mapped yet. Place your locally extracted "
            "Star Citizen .proto stubs under bridge/proto/, run scripts/dump_actions.py "
            "on Windows, and map TelemetryStream fields into docs/API_CONTRACT.md format."
        )

    def trigger_action(self, action_id: str) -> tuple[bool, str]:
        return False, f"grpc_not_connected:{action_id}"

    def set_pip(self, pool_id: str, target: int) -> tuple[bool, str]:
        return False, "pip_control_unsupported"

    def set_mode(self, mode: str) -> tuple[bool, str]:
        return False, "mode_override_mock_only"
