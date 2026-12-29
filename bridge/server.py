#!/usr/bin/env python3
"""StarDeck For HarmonyOS — Python PC Bridge (Mock & Star Citizen gRPC).

Usage:
  python3 server.py --mock --host 0.0.0.0 --port 29430 --hz 10
  python3 server.py --mode grpc --passphrase <PASSPHRASE> --host 0.0.0.0 --port 29430
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import socket
import threading
import time
from typing import Any, Callable
from urllib.parse import parse_qs, urlparse

from grpc_adapter import GrpcConfig, StarCitizenGrpcSource
from mock_source import MockTelemetrySource

PROTOCOL_VERSION = "0.2"
BRIDGE_VERSION = "0.3.0"
REPO_URL = "https://github.com/Natsuho-1947/StarDeck-For-HarmonyOS"

logger = logging.getLogger("stardeck-bridge")


def get_lan_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("10.255.255.255", 1))
            return str(s.getsockname()[0])
    except OSError:
        return "127.0.0.1"


def build_hello_message(source_name: str, source: MockTelemetrySource, stream_hz: int) -> dict[str, Any]:
    return {
        "type": "hello",
        "ts": int(time.time() * 1000),
        "protocolVersion": PROTOCOL_VERSION,
        "source": source_name,
        "bridgeVersion": BRIDGE_VERSION,
        "streamHz": stream_hz,
        "capabilities": source.capabilities,
        "actions": source.actions,
    }


def handle_client_command(
    source: MockTelemetrySource,
    payload: dict[str, Any],
) -> dict[str, Any] | None:
    msg_type = payload.get("type")
    req_id = payload.get("reqId", "")
    now_ms = int(time.time() * 1000)

    if msg_type == "ping":
        return {"type": "pong", "ts": now_ms, "clientTs": payload.get("clientTs", 0)}

    if msg_type == "trigger_action":
        action_id = str(payload.get("actionId", ""))
        hold_ms = int(payload.get("holdMs", 0)) if isinstance(payload.get("holdMs"), (int, float)) else 0
        ok, message = source.trigger_action(action_id, hold_ms=hold_ms)
        return {
            "type": "action_result",
            "ts": now_ms,
            "reqId": req_id,
            "actionId": action_id,
            "ok": ok,
            "message": message,
        }

    if msg_type == "set_power_bool":
        key = str(payload.get("key", ""))
        value = bool(payload.get("value", False))
        ok, message = source.set_power_bool(key, value)
        return {
            "type": "action_result",
            "ts": now_ms,
            "reqId": req_id,
            "actionId": f"set_power_bool:{key}",
            "ok": ok,
            "message": message,
        }

    if msg_type == "set_pip":
        pool_id = str(payload.get("poolId", ""))
        target = payload.get("target")
        if not source.capabilities.get("powerGridControl", False):
            return {
                "type": "action_result",
                "ts": now_ms,
                "reqId": req_id,
                "actionId": f"set_pip:{pool_id}",
                "ok": False,
                "message": "pip_control_unsupported",
            }
        ok, message = source.set_pip(pool_id, int(target) if isinstance(target, (int, float)) else -1)
        return {
            "type": "action_result",
            "ts": now_ms,
            "reqId": req_id,
            "actionId": f"set_pip:{pool_id}",
            "ok": ok,
            "message": message,
        }

    return {
        "type": "action_result",
        "ts": now_ms,
        "reqId": req_id,
        "actionId": str(msg_type or "unknown"),
        "ok": False,
        "message": "unknown_command",
    }


def _extract_token(ws: Any) -> str:
    raw_path = ""
    if hasattr(ws, "request") and ws.request is not None:
        raw_path = getattr(ws.request, "path", "") or ""
    elif hasattr(ws, "path"):
        raw_path = ws.path or ""
    query = parse_qs(urlparse(raw_path).query)
    values = query.get("token", [])
    return values[0] if values else ""


async def run_server_managed(
    args: argparse.Namespace,
    *,
    stop_event: threading.Event | None = None,
    status_cb: Callable[[dict[str, Any]], None] | None = None,
) -> None:
    def emit(payload: dict[str, Any]) -> None:
        if status_cb is not None:
            try:
                status_cb(payload)
            except Exception:
                pass

    try:
        import websockets
    except ImportError as exc:
        raise SystemExit(
            "Missing dependency 'websockets'. Install with: pip install -r bridge/requirements.txt"
        ) from exc

    if args.mock or args.mode == "mock":
        source_name = "mock"
        source: Any = MockTelemetrySource()
    else:
        source_name = "grpc"
        grpc_source = StarCitizenGrpcSource(
            GrpcConfig(
                host=args.sc_host,
                port=args.sc_port,
                passphrase=args.passphrase,
                use_tls=args.tls,
            )
        )
        grpc_source.ensure_ready()
        source = grpc_source

    clients: set[Any] = set()
    stream_hz = max(1, min(20, int(args.hz)))
    token = args.token or ""
    lan_ip = get_lan_ip()
    ws_url = f"ws://{lan_ip}:{args.port}/ws"

    def snapshot_status(running: bool = True, last_error: str = "") -> dict[str, Any]:
        game_live = True if source_name == "mock" else (getattr(source, "_latest_frame", None) is not None)
        return {
            "running": running,
            "mode": source_name,
            "bridgePort": int(args.port),
            "scHost": str(args.sc_host),
            "scPort": int(args.sc_port),
            "streamHz": stream_hz,
            "lanIp": lan_ip,
            "wsUrl": ws_url,
            "clients": len(clients),
            "gameConnected": game_live,
            "lastError": last_error,
        }

    async def ws_handler(ws: Any) -> None:
        if token and _extract_token(ws) != token:
            await ws.close(code=4401, reason="Invalid token")
            return

        clients.add(ws)
        peer = getattr(ws, "remote_address", ("?", 0))
        logger.info("Client connected: %s (total=%d)", peer, len(clients))
        emit(snapshot_status())
        try:
            await ws.send(json.dumps(build_hello_message(source_name, source, stream_hz), ensure_ascii=False))
            async for raw in ws:
                try:
                    data = json.loads(raw)
                except json.JSONDecodeError:
                    await ws.send(
                        json.dumps(
                            {
                                "type": "action_result",
                                "ts": int(time.time() * 1000),
                                "reqId": "",
                                "actionId": "parse",
                                "ok": False,
                                "message": "invalid_json",
                            }
                        )
                    )
                    continue

                if isinstance(data, dict):
                    resp = handle_client_command(source, data)
                    if resp is not None:
                        await ws.send(json.dumps(resp, ensure_ascii=False))
        except Exception as exc:
            logger.debug("Client loop ended for %s: %s", peer, exc)
        finally:
            clients.discard(ws)
            logger.info("Client disconnected: %s (total=%d)", peer, len(clients))
            emit(snapshot_status())

    async def broadcast_loop() -> None:
        tick_dt = 0.05  # Internal 20 Hz simulation tick
        send_every = max(1, round(20 / stream_hz))
        tick = 0
        last_emit = 0.0
        while stop_event is None or not stop_event.is_set():
            started = time.monotonic()
            frame = source.step(tick_dt)
            tick += 1
            if frame is not None and clients and (tick % send_every == 0):
                encoded = json.dumps(frame, ensure_ascii=False)
                await asyncio.gather(*(c.send(encoded) for c in list(clients)), return_exceptions=True)
            if (started - last_emit) >= 0.8:
                emit(snapshot_status())
                last_emit = started
            elapsed = time.monotonic() - started
            await asyncio.sleep(max(0.0, tick_dt - elapsed))

    async with websockets.serve(ws_handler, args.host, args.port):
        emit(snapshot_status())
        logger.info("============================================================")
        logger.info("StarDeck Bridge v%s running [%s] (%d Hz)", BRIDGE_VERSION, source_name, stream_hz)
        logger.info("请在 FoldS 的 LINK 输入框填入: %s", ws_url)
        logger.info("本机测试地址:                 ws://127.0.0.1:%d/ws", args.port)
        logger.info("============================================================")
        try:
            await broadcast_loop()
        finally:
            close_fn = getattr(source, "close", None)
            if callable(close_fn):
                close_fn()
            emit(snapshot_status(running=False))


async def run_server(args: argparse.Namespace) -> None:
    await run_server_managed(args)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="StarDeck For HarmonyOS Python PC Bridge")
    parser.add_argument("--mode", choices=("mock", "grpc"), default="mock", help="Telemetry source mode")
    parser.add_argument("--mock", action="store_true", help="Shortcut for --mode mock")
    parser.add_argument("--host", default="0.0.0.0", help="WebSocket bind host")
    parser.add_argument("--port", type=int, default=29430, help="WebSocket bind port")
    parser.add_argument("--hz", type=int, default=10, help="Downstream push rate (1-20 Hz)")
    parser.add_argument("--token", default="", help="Optional shared token for LAN connections")
    parser.add_argument("--sc-host", default="127.0.0.1", help="Star Citizen Telemetry API host")
    parser.add_argument("--sc-port", type=int, default=2942, help="Star Citizen Telemetry API port")
    parser.add_argument("--passphrase", default="", help="Game Telemetry session passphrase")
    parser.add_argument("--tls", action="store_true", help="Enable TLS for local gRPC (default: plaintext loopback)")
    parser.add_argument("--insecure", action="store_true", help="Deprecated alias for plaintext loopback (now default)")
    return parser.parse_args()


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="[%(asctime)s] %(levelname)s %(message)s", datefmt="%H:%M:%S")
    args = parse_args()
    try:
        asyncio.run(run_server(args))
    except KeyboardInterrupt:
        logger.info("Bridge stopped.")


if __name__ == "__main__":
    main()
