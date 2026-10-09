"""Real OS-level keyboard input injection via Win32 SendInput.

This is the "send real key inputs directly" half of the harness -- events
injected here go through the actual OS input stack (same path a physical
keyboard uses), which DirectInput's buffered device reads reflect exactly
like real hardware input. No engine changes are needed for this to work;
it's independent of debug_client.py's /input endpoint (that one is the
engine-level fallback for cases where OS-level injection doesn't reach an
exclusive-fullscreen window reliably).

Uses DIK_* codes directly (dik_codes.py) via KEYEVENTF_SCANCODE -- DirectInput
scancodes and Win32 SendInput scancodes are the same PC/AT hardware numbering,
so no translation table is needed, just an extended-key flag for the codes
DirectInput encodes in the 0x80+ range (arrow cluster, right ctrl/alt, numpad
enter/divide) -- see _is_extended() below.

stdlib-only (ctypes). No pywin32/pydirectinput dependency.
"""
from __future__ import annotations

import ctypes
import time

from . import dik_codes as DIK

INPUT_KEYBOARD = 1
KEYEVENTF_KEYUP = 0x0002
KEYEVENTF_SCANCODE = 0x0008
KEYEVENTF_EXTENDEDKEY = 0x0001

_PUL = ctypes.POINTER(ctypes.c_ulong)


class _KeyBdInput(ctypes.Structure):
    _fields_ = [
        ("wVk", ctypes.c_ushort),
        ("wScan", ctypes.c_ushort),
        ("dwFlags", ctypes.c_ulong),
        ("time", ctypes.c_ulong),
        ("dwExtraInfo", _PUL),
    ]


class _HardwareInput(ctypes.Structure):
    _fields_ = [
        ("uMsg", ctypes.c_ulong),
        ("wParamL", ctypes.c_short),
        ("wParamH", ctypes.c_ushort),
    ]


class _MouseInput(ctypes.Structure):
    _fields_ = [
        ("dx", ctypes.c_long),
        ("dy", ctypes.c_long),
        ("mouseData", ctypes.c_ulong),
        ("dwFlags", ctypes.c_ulong),
        ("time", ctypes.c_ulong),
        ("dwExtraInfo", _PUL),
    ]


class _InputUnion(ctypes.Union):
    # Full union (all three variants) even though only .ki is ever populated
    # here -- matches the real Win32 INPUT ABI's size/alignment exactly,
    # which matters because SendInput is handed sizeof(this struct) directly.
    _fields_ = [("ki", _KeyBdInput), ("mi", _MouseInput), ("hi", _HardwareInput)]


class _Input(ctypes.Structure):
    _fields_ = [("type", ctypes.c_ulong), ("ii", _InputUnion)]


def _is_extended(dik: int) -> bool:
    """DIK codes >= 0x80 are DirectInput's encoding of the E0-prefixed
    'extended' PC/AT scancodes (right ctrl/alt, arrow cluster, numpad
    enter/divide, insert/delete/home/end/pgup/pgdn) -- see dik_codes.py's
    module docstring. The real scan code SendInput needs is the low byte."""
    return dik >= 0x80


def _scan_code(dik: int) -> int:
    return (dik & 0x7F) if _is_extended(dik) else dik


def _send_key(dik: int, key_up: bool) -> None:
    flags = KEYEVENTF_SCANCODE
    if key_up:
        flags |= KEYEVENTF_KEYUP
    if _is_extended(dik):
        flags |= KEYEVENTF_EXTENDEDKEY

    extra = ctypes.c_ulong(0)
    inp = _Input(
        type=INPUT_KEYBOARD,
        ii=_InputUnion(
            ki=_KeyBdInput(
                wVk=0,
                wScan=_scan_code(dik),
                dwFlags=flags,
                time=0,
                dwExtraInfo=ctypes.pointer(extra),
            )
        ),
    )
    sent = ctypes.windll.user32.SendInput(1, ctypes.pointer(inp), ctypes.sizeof(inp))
    if sent != 1:
        err = ctypes.get_last_error()
        raise OSError(f"SendInput failed for dik=0x{dik:02x} (GetLastError={err})")


def key_down(dik: int) -> None:
    """Press and hold a key (DIK_* code). Pair with key_up()."""
    _send_key(dik, key_up=False)


def key_up(dik: int) -> None:
    """Release a previously-pressed key (DIK_* code)."""
    _send_key(dik, key_up=True)


def tap(dik: int, hold_seconds: float = 0.05) -> None:
    """Press and release a key, holding for `hold_seconds` in between.

    0.05s is comfortably above what the engine's own 200ms open-keybind
    debounce (zone_inventory.script's keybind_pass) needs to register as a
    real press, not a hold-through.
    """
    key_down(dik)
    time.sleep(hold_seconds)
    key_up(dik)


def combo(*diks: int, hold_seconds: float = 0.05) -> None:
    """Press all given keys together (in order), hold, then release in
    reverse order -- e.g. combo(DIK.DIK_LMENU, DIK.DIK_TAB) for Alt+Tab."""
    for d in diks:
        key_down(d)
    time.sleep(hold_seconds)
    for d in reversed(diks):
        key_up(d)


_ASCII_LOWER_TO_DIK = {
    **{chr(ord("a") + i): getattr(DIK, f"DIK_{chr(ord('A') + i)}") for i in range(26)},
    **{str(i): getattr(DIK, f"DIK_{i}") for i in range(1, 10)},
    "0": DIK.DIK_0,
    " ": DIK.DIK_SPACE,
}


def type_text(text: str, interval_seconds: float = 0.03) -> None:
    """Types lowercase letters, digits, and spaces only -- a convenience for
    filling simple text fields in tests, not a general keyboard-layout-aware
    typist. Unsupported characters are skipped (not raised) so a mixed-case
    or punctuated string still gets what it can through rather than aborting.
    """
    for ch in text.lower():
        dik = _ASCII_LOWER_TO_DIK.get(ch)
        if dik is None:
            continue
        tap(dik)
        time.sleep(interval_seconds)
