"""OCR and simple object/template detection over captured frames.

OCR requires pytesseract (`pip install pytesseract`) AND the actual
Tesseract-OCR binary installed separately (it's not pip-installable) --
https://github.com/UB-Mannheim/tesseract/wiki has a Windows installer. If
tesseract.exe isn't on PATH, either add it or set
`ocr.TESSERACT_CMD = r"C:\Program Files\Tesseract-OCR\tesseract.exe"` before
calling anything here.

Object/template detection uses OpenCV (`pip install opencv-python`), which
is also required for Frame.to_numpy_bgr() (debug_client.py).
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Optional

from .debug_client import Frame

TESSERACT_CMD: Optional[str] = None  # set this if tesseract.exe isn't on PATH


def _pytesseract():
    import pytesseract

    if TESSERACT_CMD:
        pytesseract.pytesseract.tesseract_cmd = TESSERACT_CMD
    return pytesseract


@dataclass
class Region:
    """A crop rectangle in frame pixel coordinates."""

    x: int
    y: int
    width: int
    height: int


def crop(frame: Frame, region: Optional[Region] = None):
    """Returns a Pillow Image, optionally cropped to `region`."""
    img = frame.to_pil()
    if region is None:
        return img
    return img.crop((region.x, region.y, region.x + region.width, region.y + region.height))


def read_text(frame: Frame, region: Optional[Region] = None, lang: str = "eng") -> str:
    """OCR the frame (or a cropped region of it). Returns raw recognized text,
    whitespace-trimmed. Empty string if nothing was recognized."""
    pytesseract = _pytesseract()
    img = crop(frame, region)
    text = pytesseract.image_to_string(img, lang=lang)
    return text.strip()


def contains_text(frame: Frame, needle: str, region: Optional[Region] = None,
                   case_sensitive: bool = False) -> bool:
    """Convenience assertion helper: does the (optionally cropped) frame's
    OCR'd text contain `needle`? This is the workhorse for test assertions
    like "did the PDA actually open" or "does the status line say BLEEDING"."""
    text = read_text(frame, region)
    if not case_sensitive:
        text, needle = text.lower(), needle.lower()
    return needle in text


@dataclass
class Match:
    x: int
    y: int
    width: int
    height: int
    confidence: float  # 0..1, template-matching correlation score


def find_template(frame: Frame, template_path: str, threshold: float = 0.85) -> Optional[Match]:
    """Locate a reference image (e.g. a cropped icon/button screenshot saved
    to disk ahead of time) within the captured frame via OpenCV template
    matching. Returns the best match if its score clears `threshold`, else
    None. This is the "object detection" primitive -- simple and dependency-
    light (no ML model), appropriate for finding a specific known UI element
    rather than open-ended scene understanding.
    """
    import cv2
    import numpy as np

    haystack = frame.to_numpy_bgr()
    needle = cv2.imread(template_path, cv2.IMREAD_COLOR)
    if needle is None:
        raise FileNotFoundError(f"could not load template image: {template_path}")

    result = cv2.matchTemplate(haystack, needle, cv2.TM_CCOEFF_NORMED)
    _, max_val, _, max_loc = cv2.minMaxLoc(result)
    if max_val < threshold:
        return None

    h, w = needle.shape[:2]
    return Match(x=max_loc[0], y=max_loc[1], width=w, height=h, confidence=float(max_val))
