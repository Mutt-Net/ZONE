"""zone_harness -- automated UI test harness for the ZONE engine.

    from tools.zone_harness import ZoneDebugClient, input_os, ocr, dik_codes as DIK

    client = ZoneDebugClient()                 # talks to --zone-debug-http
    input_os.tap(DIK.DIK_NUMPAD7)               # real OS key press: open zone_inventory
    frame = client.capture()                    # real engine frame capture
    assert ocr.contains_text(frame, "HEALTH")   # OCR assertion

See README.md in this directory for setup (engine launch flags, Python deps,
Tesseract-OCR install).
"""
from .debug_client import ZoneDebugClient, ZoneDebugError, Frame
from . import dik_codes
from . import input_os
from . import ocr

__all__ = [
    "ZoneDebugClient",
    "ZoneDebugError",
    "Frame",
    "dik_codes",
    "input_os",
    "ocr",
]
