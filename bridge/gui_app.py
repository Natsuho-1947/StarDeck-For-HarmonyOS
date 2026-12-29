#!/usr/bin/env python3
"""StarDeck For HarmonyOS — Windows Desktop Bridge GUI.

Features:
- Frameless window with custom titlebar, native Win32 drag, rounded corners, and DWM shadow
- Dark translucent card UI with collapsible live log drawer
- Encrypted credential storage via OS keyring (Windows Credential Manager / macOS Keychain)
- Editable Bridge WebSocket port (default 29430) & Star Citizen Telemetry port (default 2942)
- Live port probe & connection status indicators + collapsible log drawer
- System tray integration (pystray + Pillow M1 icon) with zero exposed console window
- Clickable M1 logo opening version & GitHub share modal
"""

from __future__ import annotations

import argparse
import asyncio
import collections
import json
import logging
import os
import socket
import sys
import threading
import time
import webbrowser
from pathlib import Path
from typing import Any

BRIDGE_DIR = Path(__file__).resolve().parent
if str(BRIDGE_DIR) not in sys.path:
    sys.path.insert(0, str(BRIDGE_DIR))

from server import BRIDGE_VERSION, PROTOCOL_VERSION, REPO_URL, get_lan_ip, run_server_managed

APP_NAME = "StarDeck Bridge"
KEYRING_SERVICE = "StarDeckForHarmonyOS"
KEYRING_ACCOUNT = "sc_passphrase"

DEFAULT_CONFIG: dict[str, Any] = {
    "mode": "grpc",
    "bridgePort": 29430,
    "scHost": "127.0.0.1",
    "scPort": 2942,
    "hz": 10,
    "useTls": False,
    "autoStart": False,
    "rememberPassphrase": True,
}


def get_resource_path(relative: str) -> Path:
    base = getattr(sys, "_MEIPASS", None)
    if base:
        return Path(base) / relative
    return BRIDGE_DIR / relative


def get_config_path() -> Path:
    if sys.platform == "win32":
        root = Path(os.environ.get("APPDATA", Path.home() / "AppData" / "Roaming"))
    else:
        root = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    return root / "StarDeck" / "config.json"


def _clamp_port(raw: Any, default: int) -> int:
    try:
        val = int(raw)
        if 1 <= val <= 65535:
            return val
    except (TypeError, ValueError):
        pass
    return default


class ConfigStore:
    """Persists non-secret bridge settings only (never writes passphrase plaintext)."""

    def __init__(self, path: Path | None = None) -> None:
        self.path = path or get_config_path()

    def load(self) -> dict[str, Any]:
        cfg = dict(DEFAULT_CONFIG)
        if not self.path.exists():
            return cfg
        try:
            raw = json.loads(self.path.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                cfg["mode"] = raw.get("mode") if raw.get("mode") in ("grpc", "mock") else DEFAULT_CONFIG["mode"]
                cfg["bridgePort"] = _clamp_port(raw.get("bridgePort"), 29430)
                cfg["scPort"] = _clamp_port(raw.get("scPort"), 2942)
                cfg["scHost"] = str(raw.get("scHost") or "127.0.0.1").strip() or "127.0.0.1"
                try:
                    cfg["hz"] = max(1, min(20, int(raw.get("hz", 10))))
                except (TypeError, ValueError):
                    cfg["hz"] = 10
                cfg["useTls"] = bool(raw.get("useTls", False))
                cfg["autoStart"] = bool(raw.get("autoStart", False))
                cfg["rememberPassphrase"] = bool(raw.get("rememberPassphrase", True))
        except Exception:
            pass
        return cfg

    def save(self, data: dict[str, Any]) -> dict[str, Any]:
        clean = {
            "mode": data.get("mode") if data.get("mode") in ("grpc", "mock") else "grpc",
            "bridgePort": _clamp_port(data.get("bridgePort"), 29430),
            "scHost": str(data.get("scHost") or "127.0.0.1").strip() or "127.0.0.1",
            "scPort": _clamp_port(data.get("scPort"), 2942),
            "hz": max(1, min(20, int(data.get("hz", 10) or 10))),
            "useTls": bool(data.get("useTls", False)),
            "autoStart": bool(data.get("autoStart", False)),
            "rememberPassphrase": bool(data.get("rememberPassphrase", True)),
        }
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.path.write_text(json.dumps(clean, ensure_ascii=False, indent=2), encoding="utf-8")
        return clean


class CredentialStore:
    """Stores SC session passphrase securely via OS keyring (Windows Credential Manager / Keychain)."""

    def __init__(self, service: str = KEYRING_SERVICE, account: str = KEYRING_ACCOUNT) -> None:
        self.service = service
        self.account = account

    @staticmethod
    def available() -> bool:
        try:
            import keyring  # noqa: F401
            return True
        except Exception:
            return False

    def load(self) -> str:
        try:
            import keyring
            val = keyring.get_password(self.service, self.account)
            return val.strip() if val else ""
        except Exception:
            return ""

    def save(self, secret: str) -> tuple[bool, str]:
        try:
            import keyring
            if secret:
                keyring.set_password(self.service, self.account, secret.strip())
                return True, "saved_to_keyring"
            return self.clear()
        except Exception as exc:
            return False, f"keyring_unavailable:{exc}"

    def clear(self) -> tuple[bool, str]:
        try:
            import keyring
            try:
                keyring.delete_password(self.service, self.account)
            except Exception:
                pass
            return True, "cleared"
        except Exception as exc:
            return False, f"keyring_unavailable:{exc}"


def probe_tcp(host: str, port: int, timeout: float = 0.25) -> bool:
    try:
        with socket.create_connection((host, int(port)), timeout=timeout):
            return True
    except OSError:
        return False


def _get_win32_hwnd(window: Any, title: str = APP_NAME) -> int:
    if sys.platform != "win32":
        return 0
    try:
        import ctypes
        from ctypes import wintypes

        hwnd = 0
        native = getattr(window, "native", None)
        handle = getattr(native, "Handle", None)
        if handle is not None:
            to_int64 = getattr(handle, "ToInt64", None)
            hwnd = int(to_int64()) if callable(to_int64) else int(handle)
        if not hwnd:
            user32 = ctypes.windll.user32
            user32.FindWindowW.argtypes = [wintypes.LPCWSTR, wintypes.LPCWSTR]
            user32.FindWindowW.restype = wintypes.HWND
            hwnd = int(user32.FindWindowW(None, title) or 0)
        return hwnd
    except Exception:
        return 0


_drag_stop_event = threading.Event()
_drag_lock = threading.Lock()


def start_windows_drag(window: Any, title: str = APP_NAME) -> bool:
    """Thread-safe hardware-cursor window drag for frameless WebView2 on Windows.

    pywebview invokes js_api on a background worker thread, where ReleaseCapture +
    SendMessageW(WM_NCLBUTTONDOWN, HTCAPTION) is silently ignored by Win32.
    Tracking GetCursorPos + GetAsyncKeyState(VK_LBUTTON) and repositioning via
    SetWindowPos(..., SWP_ASYNCWINDOWPOS) works reliably across threads and DPIs.
    """
    if sys.platform != "win32":
        return False
    try:
        import ctypes
        from ctypes import wintypes

        hwnd = _get_win32_hwnd(window, title)
        if not hwnd:
            return False

        user32 = ctypes.windll.user32

        class POINT(ctypes.Structure):
            _fields_ = [("x", ctypes.c_long), ("y", ctypes.c_long)]

        class RECT(ctypes.Structure):
            _fields_ = [
                ("left", ctypes.c_long),
                ("top", ctypes.c_long),
                ("right", ctypes.c_long),
                ("bottom", ctypes.c_long),
            ]

        user32.GetCursorPos.argtypes = [ctypes.POINTER(POINT)]
        user32.GetCursorPos.restype = wintypes.BOOL
        user32.GetWindowRect.argtypes = [wintypes.HWND, ctypes.POINTER(RECT)]
        user32.GetWindowRect.restype = wintypes.BOOL
        user32.GetAsyncKeyState.argtypes = [ctypes.c_int]
        user32.GetAsyncKeyState.restype = ctypes.c_short
        user32.GetSystemMetrics.argtypes = [ctypes.c_int]
        user32.GetSystemMetrics.restype = ctypes.c_int
        user32.SetWindowPos.argtypes = [
            wintypes.HWND,
            wintypes.HWND,
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_int,
            wintypes.UINT,
        ]
        user32.SetWindowPos.restype = wintypes.BOOL

        SM_SWAPBUTTON = 23
        vk_primary = 0x02 if user32.GetSystemMetrics(SM_SWAPBUTTON) else 0x01  # VK_RBUTTON / VK_LBUTTON

        start_pt = POINT()
        start_rect = RECT()
        if not user32.GetCursorPos(ctypes.byref(start_pt)):
            return False
        if not user32.GetWindowRect(wintypes.HWND(hwnd), ctypes.byref(start_rect)):
            return False

        global _drag_stop_event
        with _drag_lock:
            _drag_stop_event.set()
            my_stop = threading.Event()
            _drag_stop_event = my_stop

        SWP_NOSIZE = 0x0001
        SWP_NOZORDER = 0x0004
        SWP_NOACTIVATE = 0x0010
        SWP_ASYNCWINDOWPOS = 0x4000
        flags = SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS
        hwnd_ptr = wintypes.HWND(hwnd)

        def drag_loop() -> None:
            cur = POINT()
            last_x, last_y = start_rect.left, start_rect.top
            # Allow a tiny grace window for fast clicks before checking release
            started_at = time.monotonic()
            while not my_stop.is_set():
                pressed = bool(user32.GetAsyncKeyState(vk_primary) & 0x8000)
                if not pressed and (time.monotonic() - started_at) > 0.02:
                    break
                if user32.GetCursorPos(ctypes.byref(cur)):
                    nx = int(start_rect.left + (cur.x - start_pt.x))
                    ny = int(start_rect.top + (cur.y - start_pt.y))
                    if nx != last_x or ny != last_y:
                        user32.SetWindowPos(hwnd_ptr, wintypes.HWND(0), nx, ny, 0, 0, flags)
                        last_x, last_y = nx, ny
                time.sleep(0.005)

        threading.Thread(target=drag_loop, daemon=True).start()
        return True
    except Exception as exc:
        logging.getLogger("stardeck-gui").debug("Native drag failed: %s", exc)
        return False


def stop_windows_drag() -> None:
    with _drag_lock:
        _drag_stop_event.set()


def apply_windows_dwm_style(window: Any, title: str = APP_NAME) -> bool:
    """Enables native Windows 11 rounded corners, dark border, and DWM drop shadow
    on a frameless pywebview window (safe no-op on non-Windows platforms).
    """
    if sys.platform != "win32":
        return False
    try:
        import ctypes
        from ctypes import wintypes

        user32 = ctypes.windll.user32
        user32.SetWindowPos.argtypes = [
            wintypes.HWND,
            wintypes.HWND,
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_int,
            wintypes.UINT,
        ]
        user32.SetWindowPos.restype = wintypes.BOOL

        hwnd = _get_win32_hwnd(window, title)
        if not hwnd:
            return False

        dwmapi = ctypes.windll.dwmapi
        dwmapi.DwmSetWindowAttribute.argtypes = [
            wintypes.HWND,
            wintypes.DWORD,
            ctypes.c_void_p,
            wintypes.DWORD,
        ]
        dwmapi.DwmSetWindowAttribute.restype = ctypes.c_long

        def set_attr(attr: int, value: int) -> None:
            val = ctypes.c_int(value)
            dwmapi.DwmSetWindowAttribute(
                wintypes.HWND(hwnd),
                wintypes.DWORD(attr),
                ctypes.byref(val),
                wintypes.DWORD(ctypes.sizeof(val)),
            )

        # DWMWA_USE_IMMERSIVE_DARK_MODE (20) = 1
        set_attr(20, 1)
        # DWMWA_NCRENDERING_POLICY (2) = DWMNCRP_ENABLED (2)
        set_attr(2, 2)
        # DWMWA_WINDOW_CORNER_PREFERENCE (33) = DWMWCP_ROUND (2) [Windows 11+]
        set_attr(33, 2)
        # DWMWA_BORDER_COLOR (34) = COLORREF 0x00BBGGRR (warm obsidian edge #3A342B)
        set_attr(34, 0x002B343A)

        # Extend 1px non-client frame so DWM renders a crisp native drop shadow
        class MARGINS(ctypes.Structure):
            _fields_ = [
                ("cxLeftWidth", ctypes.c_int),
                ("cxRightWidth", ctypes.c_int),
                ("cyTopHeight", ctypes.c_int),
                ("cyBottomHeight", ctypes.c_int),
            ]

        dwmapi.DwmExtendFrameIntoClientArea.argtypes = [wintypes.HWND, ctypes.POINTER(MARGINS)]
        dwmapi.DwmExtendFrameIntoClientArea.restype = ctypes.c_long
        margins = MARGINS(1, 1, 1, 1)
        dwmapi.DwmExtendFrameIntoClientArea(wintypes.HWND(hwnd), ctypes.byref(margins))

        # Set explicit AppUserModelID + window HICON so taskbar/Alt+Tab use StarDeck icon, not Python's
        ico_path = get_resource_path("gui/stardeck.ico")
        if ico_path.exists():
            try:
                IMAGE_ICON = 1
                LR_LOADFROMFILE = 0x0010
                WM_SETICON = 0x0080
                ICON_SMALL = 0
                ICON_BIG = 1
                user32.LoadImageW.argtypes = [
                    wintypes.HINSTANCE,
                    wintypes.LPCWSTR,
                    wintypes.UINT,
                    ctypes.c_int,
                    ctypes.c_int,
                    wintypes.UINT,
                ]
                user32.LoadImageW.restype = wintypes.HANDLE
                user32.SendMessageW.argtypes = [
                    wintypes.HWND,
                    wintypes.UINT,
                    wintypes.WPARAM,
                    wintypes.LPARAM,
                ]
                user32.SendMessageW.restype = ctypes.c_ssize_t
                hicon_sm = user32.LoadImageW(None, str(ico_path), IMAGE_ICON, 16, 16, LR_LOADFROMFILE)
                hicon_lg = user32.LoadImageW(None, str(ico_path), IMAGE_ICON, 48, 48, LR_LOADFROMFILE)
                if hicon_sm:
                    user32.SendMessageW(wintypes.HWND(hwnd), WM_SETICON, ICON_SMALL, int(hicon_sm))
                if hicon_lg:
                    user32.SendMessageW(wintypes.HWND(hwnd), WM_SETICON, ICON_BIG, int(hicon_lg))
            except Exception as exc:
                logging.getLogger("stardeck-gui").debug("Window icon apply skipped: %s", exc)

        # Trigger frame refresh so shadow & corners appear immediately without resize
        SWP_NOMOVE = 0x0002
        SWP_NOSIZE = 0x0001
        SWP_NOZORDER = 0x0004
        SWP_FRAMECHANGED = 0x0020
        user32.SetWindowPos(
            wintypes.HWND(hwnd),
            wintypes.HWND(0),
            0,
            0,
            0,
            0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED,
        )
        return True
    except Exception as exc:
        logging.getLogger("stardeck-gui").debug("DWM style skipped: %s", exc)
        return False


class RingLogHandler(logging.Handler):
    def __init__(self, max_lines: int = 200) -> None:
        super().__init__()
        self._lines: collections.deque[str] = collections.deque(maxlen=max_lines)
        self._lock = threading.Lock()
        self.setFormatter(logging.Formatter("[%(asctime)s] %(levelname)s %(message)s", datefmt="%H:%M:%S"))

    def emit(self, record: logging.LogRecord) -> None:
        msg = self.format(record)
        with self._lock:
            self._lines.append(msg)

    def get_lines(self) -> list[str]:
        with self._lock:
            return list(self._lines)

    def clear(self) -> None:
        with self._lock:
            self._lines.clear()


class BridgeController:
    def __init__(self, log_handler: RingLogHandler) -> None:
        self._lock = threading.Lock()
        self._stop_event = threading.Event()
        self._thread: threading.Thread | None = None
        self._log_handler = log_handler
        self._status: dict[str, Any] = {
            "running": False,
            "mode": "grpc",
            "bridgePort": 29430,
            "scHost": "127.0.0.1",
            "scPort": 2942,
            "streamHz": 10,
            "lanIp": get_lan_ip(),
            "wsUrl": f"ws://{get_lan_ip()}:29430/ws",
            "clients": 0,
            "gameConnected": False,
            "lastError": "",
        }
        self._logger = logging.getLogger("stardeck-gui")

    @property
    def is_running(self) -> bool:
        with self._lock:
            return bool(self._thread and self._thread.is_alive() and self._status.get("running"))

    def status_snapshot(self, sc_host: str, sc_port: int, bridge_port: int) -> dict[str, Any]:
        lan_ip = get_lan_ip()
        with self._lock:
            snap = dict(self._status)
        if not snap.get("running"):
            snap["lanIp"] = lan_ip
            snap["bridgePort"] = bridge_port
            snap["wsUrl"] = f"ws://{lan_ip}:{bridge_port}/ws"
            snap["scHost"] = sc_host
            snap["scPort"] = sc_port
        snap["scPortListening"] = probe_tcp(sc_host, sc_port)
        return snap

    def _on_status(self, payload: dict[str, Any]) -> None:
        with self._lock:
            self._status.update(payload)

    def start(self, cfg: dict[str, Any], passphrase: str) -> tuple[bool, str]:
        if self._thread and self._thread.is_alive():
            self.stop()

        mode = cfg.get("mode", "grpc")
        if mode == "grpc" and not passphrase.strip():
            msg = "请先输入游戏设置中的 Session Passphrase，或切换到离线 MOCK 模式"
            with self._lock:
                self._status["lastError"] = msg
            return False, msg

        ns = argparse.Namespace(
            mode=mode,
            mock=(mode == "mock"),
            host="0.0.0.0",
            port=_clamp_port(cfg.get("bridgePort"), 29430),
            hz=max(1, min(20, int(cfg.get("hz", 10) or 10))),
            token="",
            sc_host=str(cfg.get("scHost") or "127.0.0.1"),
            sc_port=_clamp_port(cfg.get("scPort"), 2942),
            passphrase=passphrase.strip(),
            tls=bool(cfg.get("useTls", False)),
            insecure=False,
        )

        self._stop_event = threading.Event()
        with self._lock:
            self._status["lastError"] = ""
            self._status["running"] = True
            self._status["mode"] = mode
            self._status["bridgePort"] = ns.port
            self._status["scHost"] = ns.sc_host
            self._status["scPort"] = ns.sc_port

        def runner() -> None:
            try:
                asyncio.run(run_server_managed(ns, stop_event=self._stop_event, status_cb=self._on_status))
            except SystemExit as exc:
                self._logger.error("Bridge start failed: %s", exc)
                with self._lock:
                    self._status["running"] = False
                    self._status["lastError"] = str(exc)
            except Exception as exc:
                self._logger.error("Bridge error: %s", exc)
                with self._lock:
                    self._status["running"] = False
                    self._status["lastError"] = str(exc)
            finally:
                with self._lock:
                    self._status["running"] = False
                    self._status["clients"] = 0
                    self._status["gameConnected"] = False

        self._thread = threading.Thread(target=runner, daemon=True)
        self._thread.start()
        time.sleep(0.25)
        with self._lock:
            err = str(self._status.get("lastError") or "")
            ok = bool(self._status.get("running"))
        return (ok, err or "started") if not err else (False, err)

    def stop(self) -> tuple[bool, str]:
        self._stop_event.set()
        t = self._thread
        if t and t.is_alive():
            t.join(timeout=2.5)
        self._thread = None
        with self._lock:
            self._status["running"] = False
            self._status["clients"] = 0
            self._status["gameConnected"] = False
        self._logger.info("Bridge stopped.")
        return True, "stopped"


def build_tray_icon():
    """Loads the obsidian-gold M1 Fold-Star .ico icon (falls back to drawn icon)."""
    from PIL import Image, ImageDraw

    ico_path = get_resource_path("gui/stardeck.ico")
    if ico_path.exists():
        try:
            return Image.open(ico_path).convert("RGBA")
        except Exception:
            pass

    size = 64
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([2, 2, size - 2, size - 2], radius=14, fill=(14, 13, 10, 255), outline=(226, 179, 75, 220), width=2)
    gold = (226, 179, 75, 255)
    d.polygon([(14, 21), (29, 13), (29, 25), (20, 32), (29, 39), (29, 51), (14, 43)], fill=gold)
    d.polygon([(50, 21), (35, 13), (35, 25), (44, 32), (35, 39), (35, 51), (50, 43)], fill=gold)
    return img


class DesktopApi:
    """RPC methods exposed to bridge/gui/index.html via pywebview."""

    def __init__(
        self,
        config_store: ConfigStore,
        cred_store: CredentialStore,
        controller: BridgeController,
        log_handler: RingLogHandler,
    ) -> None:
        self._config_store = config_store
        self._cred_store = cred_store
        self._controller = controller
        self._log_handler = log_handler
        self._config = config_store.load()
        self._passphrase = cred_store.load() if self._config.get("rememberPassphrase", True) else ""
        self._window: Any = None
        self._expanded = False
        self._quit_cb: Any = None

    def attach_window(self, window: Any, quit_cb: Any = None) -> None:
        self._window = window
        self._quit_cb = quit_cb

    def get_state(self) -> dict[str, Any]:
        cfg = dict(self._config)
        status = self._controller.status_snapshot(
            sc_host=cfg["scHost"],
            sc_port=cfg["scPort"],
            bridge_port=cfg["bridgePort"],
        )
        return {
            "appName": APP_NAME,
            "bridgeVersion": BRIDGE_VERSION,
            "protocolVersion": PROTOCOL_VERSION,
            "repoUrl": REPO_URL,
            "shareText": f"StarDeck For HarmonyOS v{BRIDGE_VERSION} — 面向 HarmonyOS 设备的星际公民实时遥测副屏与控制台：{REPO_URL}",
            "config": cfg,
            "hasSavedPassphrase": bool(self._passphrase),
            "passphrase": self._passphrase,
            "keyringAvailable": self._cred_store.available(),
            "status": status,
            "logs": self._log_handler.get_lines(),
        }

    def save_settings(self, payload: dict[str, Any]) -> dict[str, Any]:
        remember = bool(payload.get("rememberPassphrase", True))
        incoming_pw = str(payload.get("passphrase", ""))
        self._config = self._config_store.save(
            {
                "mode": payload.get("mode", self._config["mode"]),
                "bridgePort": payload.get("bridgePort", self._config["bridgePort"]),
                "scHost": payload.get("scHost", self._config["scHost"]),
                "scPort": payload.get("scPort", self._config["scPort"]),
                "hz": payload.get("hz", self._config["hz"]),
                "useTls": payload.get("useTls", self._config["useTls"]),
                "autoStart": payload.get("autoStart", self._config["autoStart"]),
                "rememberPassphrase": remember,
            }
        )
        self._passphrase = incoming_pw.strip()
        cred_msg = "session_only"
        if remember and self._passphrase:
            ok, cred_msg = self._cred_store.save(self._passphrase)
            if not ok:
                cred_msg = "keyring_unavailable"
        elif not remember:
            self._cred_store.clear()
            cred_msg = "cleared"
        return {"ok": True, "credStatus": cred_msg, "state": self.get_state()}

    def start_bridge(self, payload: dict[str, Any]) -> dict[str, Any]:
        self.save_settings(payload)
        ok, msg = self._controller.start(self._config, self._passphrase)
        return {"ok": ok, "message": msg, "state": self.get_state()}

    def stop_bridge(self) -> dict[str, Any]:
        ok, msg = self._controller.stop()
        return {"ok": ok, "message": msg, "state": self.get_state()}

    def clear_passphrase(self) -> dict[str, Any]:
        self._passphrase = ""
        ok, msg = self._cred_store.clear()
        return {"ok": ok, "message": msg, "state": self.get_state()}

    def clear_logs(self) -> dict[str, Any]:
        self._log_handler.clear()
        return {"ok": True}

    def open_url(self, url: str) -> dict[str, Any]:
        if url.startswith(("https://", "http://")):
            webbrowser.open(url)
            return {"ok": True}
        return {"ok": False}

    def win_minimize(self) -> None:
        if self._window is not None:
            self._window.minimize()

    def win_start_drag(self) -> bool:
        if self._window is not None:
            return start_windows_drag(self._window, APP_NAME)
        return False

    def win_stop_drag(self) -> None:
        stop_windows_drag()

    def win_toggle_expand(self) -> bool:
        if self._window is not None:
            self._expanded = not self._expanded
            self._window.resize(560 if not self._expanded else 720, 790 if not self._expanded else 860)
        return self._expanded

    def win_close_to_tray(self) -> None:
        if self._window is not None:
            self._window.hide()

    def quit_app(self) -> None:
        if callable(self._quit_cb):
            self._quit_cb()


def main() -> None:
    if sys.platform == "win32":
        try:
            import ctypes
            ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID("com.stardeck.sdoh.bridge")
        except Exception:
            pass

    parser = argparse.ArgumentParser(description="StarDeck Bridge Desktop GUI")
    parser.add_argument("--no-tray", action="store_true", help="Disable system tray icon")
    parser.add_argument("--debug", action="store_true", help="Enable WebView DevTools")
    args = parser.parse_args()

    log_handler = RingLogHandler(max_lines=220)
    root_logger = logging.getLogger()
    root_logger.setLevel(logging.INFO)
    root_logger.addHandler(log_handler)

    try:
        import webview
    except ImportError as exc:
        raise SystemExit(
            "Missing dependency 'pywebview'. Run: pip install -r bridge/requirements.txt"
        ) from exc

    config_store = ConfigStore()
    cred_store = CredentialStore()
    controller = BridgeController(log_handler)
    api = DesktopApi(config_store, cred_store, controller, log_handler)

    html_path = get_resource_path("gui/index.html")
    if not html_path.exists():
        raise SystemExit(f"GUI asset not found: {html_path}")

    tray_icon_ref: dict[str, Any] = {"icon": None}

    window = webview.create_window(
        title=APP_NAME,
        url=html_path.as_uri(),
        js_api=api,
        width=560,
        height=790,
        min_size=(500, 680),
        frameless=True,
        easy_drag=False,
        transparent=False,
        background_color="#0B0A08",
    )

    def quit_all() -> None:
        controller.stop()
        if tray_icon_ref["icon"] is not None:
            try:
                tray_icon_ref["icon"].stop()
            except Exception:
                pass
        try:
            window.destroy()
        except Exception:
            pass

    def show_window(_icon: Any = None, _item: Any = None) -> None:
        window.show()
        try:
            window.restore()
        except Exception:
            pass
        apply_windows_dwm_style(window, APP_NAME)

    def on_shown() -> None:
        apply_windows_dwm_style(window, APP_NAME)

    try:
        window.events.shown += on_shown
    except Exception:
        pass

    def toggle_bridge_from_tray(_icon: Any = None, _item: Any = None) -> None:
        if controller.is_running:
            controller.stop()
        else:
            controller.start(api._config, api._passphrase)

    api.attach_window(window, quit_cb=quit_all)

    def start_tray() -> None:
        if args.no_tray:
            return
        try:
            import pystray
            menu = pystray.Menu(
                pystray.MenuItem("显示 StarDeck 控制台", show_window, default=True),
                pystray.MenuItem("启动 / 停止 Bridge", toggle_bridge_from_tray),
                pystray.MenuItem("打开 GitHub 项目", lambda *_: webbrowser.open(REPO_URL)),
                pystray.Menu.SEPARATOR,
                pystray.MenuItem("完全退出", lambda *_: quit_all()),
            )
            icon = pystray.Icon("StarDeckBridge", build_tray_icon(), APP_NAME, menu)
            tray_icon_ref["icon"] = icon
            icon.run()
        except Exception as exc:
            logging.getLogger("stardeck-gui").warning("Tray unavailable: %s", exc)

    if api._config.get("autoStart"):
        threading.Thread(
            target=lambda: controller.start(api._config, api._passphrase),
            daemon=True,
        ).start()

    if not args.no_tray:
        threading.Thread(target=start_tray, daemon=True).start()

    webview.start(debug=args.debug)
    controller.stop()


if __name__ == "__main__":
    main()
