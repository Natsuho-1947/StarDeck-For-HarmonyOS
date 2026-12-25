#!/usr/bin/env python3
"""Helper script to dump live Star Citizen ListTriggerableActions on Windows PC.

After placing extracted/compiled `*_pb2.py` and `*_pb2_grpc.py` files into
`bridge/proto/`, run:
  python bridge/scripts/dump_actions.py --passphrase <SESSION_PASSPHRASE>
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

PROTO_DIR = Path(__file__).resolve().parent.parent / "proto"


def main() -> None:
    parser = argparse.ArgumentParser(description="Inspect Star Citizen Telemetry API endpoints")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=2942)
    parser.add_argument("--passphrase", required=True, help="Passphrase from Star Citizen Options")
    args = parser.parse_args()

    stubs = sorted(PROTO_DIR.glob("*_pb2_grpc.py"))
    if not stubs:
        print(f"[!] No *_pb2_grpc.py stubs found in: {PROTO_DIR}")
        print("    1. Extract .proto definitions from your installed Star Citizen client.")
        print("    2. Generate Python stubs with grpcio-tools into bridge/proto/.")
        print("    3. Re-run this script to export the exact ListTriggerableActions JSON.")
        sys.exit(2)

    print(f"[i] Found stubs: {[p.name for p in stubs]}")
    print(f"[i] Target endpoint: {args.host}:{args.port} (passphrase length={len(args.passphrase)})")
    print("[i] Wire your generated service stub class here to call ListTriggerableActions.")


if __name__ == "__main__":
    main()
