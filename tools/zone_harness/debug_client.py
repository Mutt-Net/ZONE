"""Thin HTTP client for the engine's ZONE debug API (zone_debug_http.h/.cpp).

Talks to the loopback-only debug server the engine starts when launched with
`--zone-debug-http` (see the engine module's own header comment for the full
protocol). Stdlib-only (http.client) -- no `requests` dependency needed for
three simple endpoints.

The server must be explicitly enabled on the engine's command line; nothing
here can turn it on remotely, and it never listens on anything but
127.0.0.1.
"""
from __future__ import annotations

import http.client
import json
import struct
from dataclasses import dataclass


class ZoneDebugError(RuntimeError):
    """Raised when the debug API returns ok:false, or the HTTP call itself fails."""


@dataclass
class Frame:
    width: int
    height: int
    bgra: bytes  # tightly-packed, row-major, width*height*4 bytes
    # True when the swapchain is HDR10 ("ZCPQ" response): pixels are the ST2084/PQ
    # Rec.2020 signal at 8 bits/channel, not display-ready SDR. OCR/template matching
    # thresholds tuned on SDR frames may not transfer. See tools/harness/frame_tools.py
    # for decoding to nits.
    pq: bool = False

    def to_pil(self):
        """Convert to a Pillow Image (RGBA). Requires Pillow (`pip install Pillow`)."""
        from PIL import Image

        return Image.frombytes("RGBA", (self.width, self.height), self.bgra, "raw", "BGRA")

    def to_numpy_bgr(self):
        """Convert to an OpenCV-style HxWx3 BGR numpy array (drops alpha).

        Requires numpy (`pip install numpy`). Named _bgr, not _rgb, because
        that's the channel order OpenCV (cv2) expects directly -- no extra
        cvtColor needed before feeding this into cv2 functions.
        """
        import numpy as np

        arr = np.frombuffer(self.bgra, dtype=np.uint8).reshape(self.height, self.width, 4)
        return arr[:, :, :3]  # BGRA -> BGR


class ZoneDebugClient:
    def __init__(self, host: str = "127.0.0.1", port: int = 9000, timeout: float = 15.0):
        self.host = host
        self.port = port
        self.timeout = timeout

    def _conn(self) -> http.client.HTTPConnection:
        return http.client.HTTPConnection(self.host, self.port, timeout=self.timeout)

    # ------------------------------------------------------------------
    # /lua -- the general-purpose primitive. Covers console commands
    # (exec_console_cmd("...")), state queries (return db.actor.position),
    # and UI open/close (zone_inventory.open()) -- all through one endpoint.
    # ------------------------------------------------------------------
    def lua(self, code: str):
        """Run `code` on the engine's live Lua state (main thread). Returns the
        JSON-decoded value of the LAST statement's first return value, or
        None if nothing was returned. Raises ZoneDebugError on a Lua error
        or a transport failure.

        Examples:
            client.lua("exec_console_cmd('g_god 1')")
            client.lua("return db.actor.position.x")
            client.lua("zone_inventory.open()")
        """
        conn = self._conn()
        try:
            body = code.encode("utf-8")
            conn.request("POST", "/lua", body=body, headers={"Content-Type": "text/plain"})
            resp = conn.getresponse()
            raw = resp.read()
        except OSError as e:
            raise ZoneDebugError(
                f"could not reach debug API at {self.host}:{self.port} "
                f"(is the engine running with --zone-debug-http?): {e}"
            ) from e
        finally:
            conn.close()

        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError as e:
            raise ZoneDebugError(f"non-JSON response (HTTP {resp.status}): {raw!r}") from e

        if not parsed.get("ok"):
            raise ZoneDebugError(f"Lua error: {parsed.get('error', '<no message>')}")
        return parsed.get("result")

    # ------------------------------------------------------------------
    # /capture -- synchronous swapchain capture (native-VK renderer only).
    # ------------------------------------------------------------------
    def capture(self) -> Frame:
        conn = self._conn()
        try:
            conn.request("GET", "/capture")
            resp = conn.getresponse()
            raw = resp.read()
        except OSError as e:
            raise ZoneDebugError(
                f"could not reach debug API at {self.host}:{self.port} "
                f"(is the engine running with --zone-debug-http?): {e}"
            ) from e
        finally:
            conn.close()

        if resp.status != 200:
            try:
                err = json.loads(raw).get("error")
            except json.JSONDecodeError:
                err = raw[:200]
            raise ZoneDebugError(f"capture failed (HTTP {resp.status}): {err}")

        if raw[:4] not in (b"ZCAP", b"ZCPQ"):
            raise ZoneDebugError(f"unexpected capture response header: {raw[:16]!r}")

        width, height = struct.unpack_from("<II", raw, 4)
        bgra = raw[12:]
        expected = width * height * 4
        if len(bgra) != expected:
            raise ZoneDebugError(
                f"capture payload size mismatch: expected {expected} bytes for "
                f"{width}x{height}, got {len(bgra)}"
            )
        return Frame(width=width, height=height, bgra=bgra, pq=raw[:4] == b"ZCPQ")

    # ------------------------------------------------------------------
    # /input -- engine-level synthetic key injection (CInput::InjectKey).
    # Prefer input_os.py's real OS-level SendInput for most test scripts;
    # this exists as the engine-side fallback for exclusive-fullscreen
    # edge cases where SendInput doesn't reach the game reliably.
    # ------------------------------------------------------------------
    def inject_key(self, dik: int, action: str = "tap") -> None:
        if action not in ("press", "release", "tap"):
            raise ValueError("action must be 'press', 'release', or 'tap'")
        conn = self._conn()
        try:
            body = json.dumps({"dik": dik, "action": action}).encode("utf-8")
            conn.request("POST", "/input", body=body, headers={"Content-Type": "application/json"})
            resp = conn.getresponse()
            raw = resp.read()
        except OSError as e:
            raise ZoneDebugError(
                f"could not reach debug API at {self.host}:{self.port} "
                f"(is the engine running with --zone-debug-http?): {e}"
            ) from e
        finally:
            conn.close()

        parsed = json.loads(raw)
        if not parsed.get("ok"):
            raise ZoneDebugError(f"inject_key failed: {parsed.get('error', '<no message>')}")
