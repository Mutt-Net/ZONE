# zone_harness — automated UI test harness

Drives the game directly: real OS-level key input, real captured frames from
the engine's own swapchain, and OCR/template matching over them — for
writing scripted tests of ZONE's UI (open the inventory, check the right
things are on screen, close it again) without a human at the keyboard.

Launching, soaking and measuring the engine (build, smoke/soak tests, frametimes,
same-session A/B) live in the sibling PowerShell runner `tools/harness` -- see its README.
With an HDR10 swapchain, `capture()` returns `Frame.pq == True`: pixels are the PQ-encoded
Rec.2020 signal, so thresholds tuned on SDR frames may not transfer.

## Pieces

| Module | What it does |
|---|---|
| `debug_client.py` | HTTP client for the engine's debug API (`/lua`, `/capture`, `/input`) |
| `input_os.py` | Real OS-level key injection via `SendInput` — the actual input path, not a synthetic shortcut |
| `ocr.py` | OCR (pytesseract) and template matching (OpenCV) over captured frames |
| `dik_codes.py` | `DIK_*` scancode constants — same numbering the engine and Win32 `SendInput` both use |
| `example_test.py` | Runnable end-to-end example (open inventory, verify, capture, OCR) |

## Setup

1. **Python packages** (from `B:\Z.O.N.E`):
   ```
   pip install -r tools\zone_harness\requirements.txt
   ```
2. **Tesseract-OCR** (only needed for `ocr.read_text`/`ocr.contains_text`; template
   matching and everything else works without it) — this is a separate binary,
   not pip-installable: https://github.com/UB-Mannheim/tesseract/wiki. If it's
   not on `PATH` after installing, point the harness at it explicitly:
   ```python
   from tools.zone_harness import ocr
   ocr.TESSERACT_CMD = r"C:\Program Files\Tesseract-OCR\tesseract.exe"
   ```
3. **Launch the engine** with the debug API enabled — it is off by default:
   ```
   AnomalyVulkanAVX2.exe --zone-debug-http --zone-debug-http-port 9000
   ```
   (Port defaults to 9000 if `--zone-debug-http-port` is omitted.)

## Quick start

```python
from tools.zone_harness import ZoneDebugClient, input_os, ocr, dik_codes as DIK

client = ZoneDebugClient(port=9000)

# Real key press — actual OS SendInput, same input path a physical key uses.
input_os.tap(DIK.DIK_NUMPAD7)  # zone_inventory's dev key (zone_ui.ltx [inventory] dev_key)

# Exact state check via Lua, running on the engine's live game state.
assert client.lua("return zone_inventory.is_open()")

# Real frame capture (native-VK renderer's own swapchain, not a screen scrape).
frame = client.capture()
frame.to_pil().save("capture.png")

# OCR assertion.
assert ocr.contains_text(frame, "HEALTH")
```

Run the bundled example (engine must already be running with the flags above):
```
python -m tools.zone_harness.example_test
```

## The three endpoints, briefly

Full protocol documentation lives in the engine source
(`engine/src/xrGame/zone_debug_http.h`) — this is a summary.

- **`POST /lua`** — runs arbitrary Lua against the live game state on the
  engine's main thread. This is the general-purpose primitive: console
  commands (`exec_console_cmd("g_god 1")`), state queries
  (`return db.actor.position.x`), UI open/close
  (`zone_inventory.open()`) — all through this one call, no bespoke endpoint
  needed per action.
- **`GET /capture`** — synchronous real frame capture. **Native-VK renderer
  only** (`AnomalyVulkanAVX2.exe`) — the DX12 build doesn't implement this
  hook and will report the capture as unsupported.
- **`POST /input`** — engine-level synthetic key injection
  (`CInput::InjectKey`), as an alternative to `input_os.py`'s real OS
  `SendInput` for edge cases (e.g. exclusive fullscreen) where OS-level
  injection doesn't reach the game reliably. Prefer `input_os.py` for most
  tests — it exercises the real input path end to end.

## Safety note

The debug API is equivalent to local arbitrary code execution in the game
process (`/lua` can do anything Lua can) — that's exactly why it:
- only ever binds to `127.0.0.1` (hardcoded, not configurable),
- is off unless the engine is launched with `--zone-debug-http` explicitly.

Never enable it on a machine you don't trust every local process on, and
don't build anything that exposes this port beyond loopback.
