"""Star Citizen official local gRPC Telemetry API adapter (127.0.0.1:2942).

Aligned with official `cig-oss/starcitizen-sdk` (`sc.game.telemetry.v1`):
- Metadata authentication: `("authorization", f"Bearer {passphrase}")`
  ("Bearer " is case-sensitive per api.proto comments.)
- RPCs:
  - `TelemetryStream(TelemetryStreamRequest) -> stream TelemetryStreamResponse`
  - `ListTriggerableActions(ListTriggerableActionsRequest) -> ListTriggerableActionsResponse`
  - `TriggerGameAction(TriggerGameActionRequest{action_name, hold_ms}) -> TriggerGameActionResponse`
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


def build_auth_metadata(passphrase: str) -> list[tuple[str, str]]:
    """Build gRPC metadata required by GameTelemetryService."""
    return [("authorization", f"Bearer {passphrase}")]


class StarCitizenGrpcSource:
    """Adapter scaffold for live Star Citizen v1 gRPC Telemetry API.

    Compile `api.proto` and `types.proto` from `cig-oss/starcitizen-sdk`
    (or locally extracted client descriptors) into `bridge/proto/` with
    `grpcio-tools`, then map `TelemetryStreamResponse` fields to
    `docs/API_CONTRACT.md` v0.2 format (excluding `GameDebugInfo`).
    """

    def __init__(self, config: GrpcConfig) -> None:
        self.config = config
        self._actions: list[dict[str, Any]] = []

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
        return list(self._actions)

    def ensure_ready(self) -> None:
        if not self.config.passphrase:
            raise RuntimeError(
                "Missing --passphrase. Enable Game Telemetry inside Star Citizen "
                "(Options -> Comms, FOIP, VR & Head Tracking) and pass the passphrase."
            )
        _ = build_auth_metadata(self.config.passphrase)
        try:
            import grpc  # noqa: F401
        except ImportError as exc:
            raise RuntimeError(
                "grpcio is not installed. Run: pip install -r bridge/requirements.txt"
            ) from exc

        raise NotImplementedError(
            "gRPC Python stubs are not compiled in bridge/proto/ yet. Compile "
            "sc/game/telemetry/v1/{api,types}.proto using grpcio-tools locally "
            "and wire TelemetryStream / ListTriggerableActions / TriggerGameAction."
        )

    def trigger_action(self, action_id: str, hold_ms: int = 0) -> tuple[bool, str]:
        return False, f"grpc_not_connected:{action_id}:{hold_ms}"

    def set_power_bool(self, key: str, value: bool) -> tuple[bool, str]:
        return False, f"power_bool_not_wired:{key}:{value}"

    def set_pip(self, pool_id: str, target: int) -> tuple[bool, str]:
        return False, "pip_control_unsupported"
