#!/usr/bin/env python3
"""Dump live Star Citizen ListTriggerableActions to bridge/actions.json on Windows PC.

Usage:
  python bridge/scripts/dump_actions.py --passphrase <SESSION_PASSPHRASE>
  python bridge/scripts/dump_actions.py --passphrase <SESSION_PASSPHRASE> --tls
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

BRIDGE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BRIDGE_DIR))

from grpc_adapter import build_auth_metadata, load_generated_stubs


def main() -> None:
    parser = argparse.ArgumentParser(description="Export Star Citizen ListTriggerableActions")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=2942)
    parser.add_argument("--passphrase", required=True, help="Passphrase from Star Citizen Options")
    parser.add_argument("--tls", action="store_true", help="Use TLS channel (default: plaintext loopback)")
    parser.add_argument("--out", default=str(BRIDGE_DIR / "actions.json"))
    args = parser.parse_args()

    import grpc

    api_pb2, api_pb2_grpc = load_generated_stubs()
    target = f"{args.host}:{args.port}"
    channel = (
        grpc.secure_channel(target, grpc.ssl_channel_credentials())
        if args.tls
        else grpc.insecure_channel(target)
    )
    stub = api_pb2_grpc.GameTelemetryServiceStub(channel)
    resp = stub.ListTriggerableActions(
        api_pb2.ListTriggerableActionsRequest(),
        metadata=build_auth_metadata(args.passphrase),
        timeout=5.0,
    )

    actions = [
        {
            "action_name": a.action_name,
            "category": a.category,
            "holdable": bool(a.holdable),
        }
        for a in resp.actions
    ]
    out_path = Path(args.out)
    out_path.write_text(json.dumps(actions, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"[OK] Exported {len(actions)} actions -> {out_path}")
    for cat in sorted({a["category"] for a in actions}):
        cnt = sum(1 for a in actions if a["category"] == cat)
        print(f"  - {cat}: {cnt}")


if __name__ == "__main__":
    main()
