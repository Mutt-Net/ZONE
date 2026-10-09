"""Example end-to-end harness test: open the ZONE inventory window, capture
the real frame, and assert on it two ways -- a Lua state query (exact,
cheap) and an OCR text check (approximate, but verifies pixels actually
changed on screen, not just internal state).

Run with the engine already launched with:
    --zone-debug-http --zone-debug-http-port 9000

    python -m tools.zone_harness.example_test
"""
from __future__ import annotations

import sys
import time

from . import dik_codes as DIK
from . import input_os, ocr
from .debug_client import ZoneDebugClient, ZoneDebugError


def main() -> int:
    client = ZoneDebugClient(port=9000)

    # Sanity check: can we even reach the debug API?
    try:
        alive = client.lua("return true")
    except ZoneDebugError as e:
        print(f"FAIL: could not reach debug API: {e}")
        print("Is the engine running with --zone-debug-http?")
        return 1
    print(f"debug API reachable: {alive}")

    # State check before: inventory should be closed.
    was_open = client.lua("return zone_inventory.is_open()")
    print(f"zone_inventory.is_open() before: {was_open}")

    # Real OS-level key press -- the actual dev key (default DIK_NUMPAD7,
    # configurable in zone_ui.ltx [inventory] dev_key).
    print("pressing DIK_NUMPAD7 (real OS SendInput)...")
    input_os.tap(DIK.DIK_NUMPAD7)
    time.sleep(0.3)  # let the window construct + first Update() pass render

    # State check after: exact, via Lua.
    now_open = client.lua("return zone_inventory.is_open()")
    print(f"zone_inventory.is_open() after: {now_open}")
    if not now_open:
        print("FAIL: inventory did not report open after the keypress")
        return 1

    # Pixel check: capture the real frame and OCR it.
    print("capturing frame...")
    frame = client.capture()
    print(f"captured {frame.width}x{frame.height}")
    frame.to_pil().save("zone_harness_capture.png")
    print("saved zone_harness_capture.png")

    found_health = ocr.contains_text(frame, "HEALTH")
    print(f"OCR found 'HEALTH' on screen: {found_health}")

    # Clean up: close it again the same way.
    input_os.tap(DIK.DIK_NUMPAD7)
    time.sleep(0.2)
    closed = client.lua("return zone_inventory.is_open()")
    print(f"zone_inventory.is_open() after second tap: {closed}")

    if not found_health:
        print("FAIL: expected 'HEALTH' somewhere in the captured frame")
        return 1

    print("PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
