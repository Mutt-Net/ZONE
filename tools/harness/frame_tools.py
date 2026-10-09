"""Offline analysis of raw /capture dumps (*.bgra, as written by ZoneHarness.psm1
Save-ZoneCapture: 4-byte magic + u32 width + u32 height + BGRA8 pixels).

  "ZCAP"  SDR swapchain, display-referred 8-bit.
  "ZCPQ"  HDR10 swapchain: ST2084 (PQ) encoded Rec.2020, reduced to 8 bits/channel.

Commands:
  diff REF OTHER [OTHER...]   per-capture shift vs REF: mean abs diff, signed per-channel
                              shift (R,G,B), luma and saturation shift, p99 abs diff.
                              A grading change shows as a systematic signed shift;
                              motion/noise as abs diff with ~zero signed shift. Compare
                              against a REF-vs-REF-later pair to know the noise floor.
  transfer REF TARGET         binned luma transfer curve REF -> TARGET (shape of a
                              difference: uniform scale vs highlight compression etc.).
  matrix FILE FILE [FILE...]  all-pairs mean abs diff, plus the same restricted to the
                              brightest 2% of pixels of the first file (e.g. a sun/flare
                              region). For phase sequences: compare each phase with its
                              neighbours, not only with the first.
  preview FILE [FILE...]      write FILE.png. PQ frames are decoded to nits, mapped to
                              Rec.709 and tonemapped for viewing (prints nits stats).

Only compare captures from the SAME game session: a new game picks its own weather and
time of day, so cross-session frames differ for reasons unrelated to rendering.

Requires numpy and Pillow. Run with: python frame_tools.py <command> ...
"""
from __future__ import annotations

import os
import sys

import numpy as np
from PIL import Image

LUMA = np.array([0.2126, 0.7152, 0.0722])


def load(path: str) -> tuple[bytes, np.ndarray]:
    """Returns (magic, RGB float array 0..255)."""
    raw = open(path, "rb").read()
    magic = raw[:4]
    if magic not in (b"ZCAP", b"ZCPQ"):
        raise SystemExit(f"{path}: not a capture (magic {magic!r})")
    w = int.from_bytes(raw[4:8], "little")
    h = int.from_bytes(raw[8:12], "little")
    bgra = np.frombuffer(raw, np.uint8, offset=12).reshape(h, w, 4)
    return magic, bgra[:, :, 2::-1].astype(np.float64)


def cmd_diff(ref_path: str, others: list[str]) -> None:
    _, ref = load(ref_path)
    rl, rs = ref @ LUMA, ref.max(axis=2) - ref.min(axis=2)
    print(f"{'capture':44s} {'absdiff':>7s} {'dR':>6s} {'dG':>6s} {'dB':>6s} {'dLuma':>6s} {'dSat':>6s} {'p99abs':>6s}")
    for p in others:
        _, img = load(p)
        if img.shape != ref.shape:
            print(f"{os.path.basename(p):44s} size differs from REF, skipped")
            continue
        d = img - ref
        absd = np.abs(d).mean(axis=2)
        sat = img.max(axis=2) - img.min(axis=2)
        print(f"{os.path.basename(p):44s} {absd.mean():7.2f} {d[..., 0].mean():6.2f} {d[..., 1].mean():6.2f} "
              f"{d[..., 2].mean():6.2f} {(img @ LUMA - rl).mean():6.2f} {(sat - rs).mean():6.2f} {np.percentile(absd, 99):6.1f}")


def cmd_matrix(paths: list[str]) -> None:
    ims = [load(p)[1] for p in paths]
    names = [os.path.splitext(os.path.basename(p))[0] for p in paths]
    print(" " * 12 + " ".join(f"{n[:9]:>9}" for n in names))
    for i, a in enumerate(ims):
        print(f"{names[i][:12]:>12}" + " ".join(f"{np.abs(a - b).mean():9.2f}" for b in ims))
    lum = ims[0] @ LUMA
    m = lum > np.percentile(lum, 98)
    print("brightest-2%-of-first region:", " ".join(f"{np.abs(x - ims[0])[m].mean():.2f}" for x in ims))


def cmd_transfer(ref_path: str, target_path: str) -> None:
    _, ref = load(ref_path)
    _, tgt = load(target_path)
    m = (ref.max(axis=2) > 8) & (ref.max(axis=2) < 247) & (tgt.max(axis=2) < 247)
    lx, ly = (ref @ LUMA)[m], (tgt @ LUMA)[m]
    bins = np.linspace(0, 255, 9)
    idx = np.digitize(lx, bins)
    pairs = [f"{lx[idx == i].mean():.0f}->{ly[idx == i].mean():.0f}" for i in range(1, 9) if (idx == i).sum() > 500]
    print(f"luma transfer {os.path.basename(ref_path)} -> {os.path.basename(target_path)} ({m.sum()} px): " + " ".join(pairs))


# ST2084 (PQ) constants
_M1, _M2 = 2610 / 16384, 2523 / 4096 * 128
_C1, _C2, _C3 = 3424 / 4096, 2413 / 4096 * 32, 2392 / 4096 * 32
_REC2020_TO_709 = np.array([[1.6605, -0.5876, -0.0728], [-0.1246, 1.1329, -0.0083], [-0.0182, -0.1006, 1.1187]])


def pq_to_nits(e: np.ndarray) -> np.ndarray:
    p = np.power(np.clip(e, 0, 1), 1 / _M2)
    return 10000 * np.power(np.maximum(p - _C1, 0) / (_C2 - _C3 * p), 1 / _M1)


def cmd_preview(paths: list[str], ref_white: float = 200.0) -> None:
    for p in paths:
        magic, rgb = load(p)
        out = os.path.splitext(p)[0] + ".png"
        if magic == b"ZCAP":
            Image.fromarray(rgb.astype(np.uint8)).save(out)
            print(f"{os.path.basename(p)}: SDR -> {out}")
            continue
        nits = np.clip(pq_to_nits(rgb / 255) @ _REC2020_TO_709.T, 0, None)
        y = nits @ LUMA
        q = np.percentile(y, [1, 50, 90, 99, 99.9])
        print(f"{os.path.basename(p)}: HDR10 luminance nits p1 {q[0]:.1f} median {q[1]:.1f} p90 {q[2]:.1f} "
              f"p99 {q[3]:.1f} p99.9 {q[4]:.1f} max {y.max():.0f} -> {out} (tonemapped preview)")
        x = nits / ref_white
        x = x * (1 / (1 + x @ LUMA))[..., None] * 1.6
        srgb = np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(np.clip(x, 0, None), 1 / 2.4) - 0.055)
        Image.fromarray((np.clip(srgb, 0, 1) * 255 + 0.5).astype(np.uint8)).save(out)


def main(argv: list[str]) -> int:
    if len(argv) < 2 or argv[0] not in ("diff", "transfer", "preview", "matrix"):
        print(__doc__)
        return 2
    if argv[0] == "diff":
        cmd_diff(argv[1], argv[2:])
    elif argv[0] == "matrix":
        cmd_matrix(argv[1:])
    elif argv[0] == "transfer":
        cmd_transfer(argv[1], argv[2])
    else:
        cmd_preview(argv[1:])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
