#!/usr/bin/env python3
"""make_playtest.py - stage a standalone playtest release of the game folder.

Stages <out>/<name>/ from the live game folder (B:/STALKER-ZONE): db/ and gamedata/ are hardlinked (same volume:
instant, no extra space; minus dev junk), bin/ gets only the two fork exes (+ pdbs, for readable crash stacks)
and the DLLs they load, appdata/ only a user.ltx made from the live one (no saves / logs / caches / backups,
machine-specific values dropped) and the warm shader caches. Adds the launch scripts and README from tools/release/. Writes MANIFEST.txt
(engine / Z.O.N.E commits, every file with its size).

  python make_playtest.py --name ZONE-playtest-2026-10-29 [--out B:/ZONE_release]
"""
import argparse, os, shutil, subprocess, sys, time

GAME = "B:/STALKER-ZONE"
ZONE = "B:/Z.O.N.E"
BUILD = ZONE + "/engine/_build/MSVS.MSVC.Ninja.AVX2/Binaries/RelWithDebInfo"
HERE = os.path.dirname(os.path.abspath(__file__))

# bin: (source, name in the release)
BIN = [
    (GAME + "/bin/AnomalyVulkanAVX2.exe", "AnomalyVulkanAVX2.exe"),
    (GAME + "/bin/AnomalyVulkanAVX2.pdb", "AnomalyVulkanAVX2.pdb"),
    (BUILD + "/AnomalyDX11AVX2.exe", "AnomalyDX11AVX2.exe"),
    (BUILD + "/AnomalyDX11AVX2.pdb", "AnomalyDX11AVX2.pdb"),
] + [(GAME + "/bin/" + d, d) for d in (
    "dxcompiler.dll",        # Vulkan: game shaders -> SPIR-V at run time
    "icuuc65.dll", "icudt65.dll", "tbb.dll", "discord_game_sdk.dll",
    "soft_oal.dll", "alsoft.ini",  # OpenAL Soft (sound)
)]
ROOT_FILES = ["fsgame.ltx", "commandline.txt", "default-44100.mhr", "default-48000.mhr"]

# gamedata: left out (mod-installer / OS leftovers, disabled files, backups)
SKIP_DIRS = {"fomod", "old_shit"}
SKIP_EXT = {".bak", ".back", ".mohidden", ".script1", ".orig"}
SKIP_NAMES = {".ds_store", "thumbs.db"}

COPY_NOT_LINK = ["gamedata/configs/axr_options.ltx"]

# user.ltx: lines dropped (machine-specific: the engine picks the desktop's), values forced
ULTX_DROP = ("vid_mode ",)
ULTX_SET = {"r4_hdr10_on": "0"}  # (HDR10 needs Windows HDR on the tester's display; the HDR page explains it)


def git(repo, *a):
    return subprocess.run(["git", "-C", repo, *a], capture_output=True, text=True).stdout.strip()


def link_tree(src, dst, files):
    n = 0
    for root, dirs, names in os.walk(src):
        rel = os.path.relpath(root, src)
        dirs[:] = [d for d in dirs if not (rel == "." and d.lower() in SKIP_DIRS)]
        for f in names:
            if f.lower() in SKIP_NAMES or os.path.splitext(f)[1].lower() in SKIP_EXT:
                continue
            s = os.path.join(root, f)
            d = os.path.join(dst, rel, f)
            os.makedirs(os.path.dirname(d), exist_ok=True)
            os.link(s, d)
            files.append((os.path.relpath(d, files_root), os.path.getsize(s)))
            n += 1
    return n


def main():
    global files_root
    ap = argparse.ArgumentParser()
    ap.add_argument("--name", required=True)
    ap.add_argument("--out", default="B:/ZONE_release")
    ap.add_argument("--no-shader-cache", action="store_true", help="ship without the warm shader caches")
    a = ap.parse_args()
    out = os.path.join(a.out, a.name)
    if os.path.exists(out):
        sys.exit(f"{out} exists - remove it first")
    files_root = out
    files = []
    t0 = time.time()

    os.makedirs(os.path.join(out, "bin"))
    for s, n in BIN:
        shutil.copy2(s, os.path.join(out, "bin", n))
        files.append(("bin/" + n, os.path.getsize(s)))
    for f in ROOT_FILES:
        shutil.copy2(os.path.join(GAME, f), os.path.join(out, f))
        files.append((f, os.path.getsize(os.path.join(GAME, f))))
    for f in os.listdir(os.path.join(HERE, "files")):
        shutil.copy2(os.path.join(HERE, "files", f), os.path.join(out, f))
        files.append((f, os.path.getsize(os.path.join(out, f))))

    os.makedirs(os.path.join(out, "appdata"))
    lines = open(os.path.join(GAME, "appdata", "user.ltx"), encoding="cp1251", errors="replace").read().splitlines()
    res = []
    for l in lines:
        if l.startswith(ULTX_DROP):
            continue
        k = l.split(" ", 1)[0]
        res.append(f"{k} {ULTX_SET[k]}" if k in ULTX_SET else l)
    open(os.path.join(out, "appdata", "user.ltx"), "w", encoding="cp1251", newline="\r\n").write("\n".join(res) + "\n")
    files.append(("appdata/user.ltx", os.path.getsize(os.path.join(out, "appdata", "user.ltx"))))

    # The shader caches (D3D bytecode, SPIR-V keyed by everything the compiler is given: GPU-independent), so the
    # first load is not a minutes-long compile. Copies: the game adds to them.
    if not a.no_shader_cache:
        for c in ("r4", "r5vk_spv"):
            src = os.path.join(GAME, "appdata", "shaders_cache", c)
            if os.path.isdir(src):
                shutil.copytree(src, os.path.join(out, "appdata", "shaders_cache", c))
                for root, _, names in os.walk(os.path.join(out, "appdata", "shaders_cache", c)):
                    for f in names:
                        files.append((os.path.relpath(os.path.join(root, f), out), os.path.getsize(os.path.join(root, f))))

    nd = link_tree(os.path.join(GAME, "db"), os.path.join(out, "db"), files)
    ng = link_tree(os.path.join(GAME, "gamedata"), os.path.join(out, "gamedata"), files)

    # The game rewrites these in gamedata (options / MCM state): real copies, or the release would edit the live game's.
    for rel in COPY_NOT_LINK:
        d = os.path.join(out, rel)
        if os.path.exists(d):
            os.remove(d)
            shutil.copy2(os.path.join(GAME, rel), d)

    eng, zone = git(ZONE + "/engine", "rev-parse", "--short", "HEAD"), git(ZONE, "rev-parse", "--short", "HEAD")
    dirty = git(ZONE + "/engine", "status", "--short")
    total = sum(s for _, s in files)
    with open(os.path.join(out, "MANIFEST.txt"), "w", encoding="utf-8", newline="\r\n") as m:
        m.write(f"{a.name}\nengine {eng}{' (DIRTY)' if dirty else ''}, Z.O.N.E {zone}, staged {time.strftime('%Y-%m-%d %H:%M')}\n")
        m.write(f"{len(files)} files, {total / 2**30:.1f} GB\n\n")
        for p, s in sorted(files):
            m.write(f"{s:>12}  {p.replace(os.sep, '/')}\n")
    print(f"staged {out}: {len(files)} files ({nd} db, {ng} gamedata), {total / 2**30:.1f} GB, engine {eng}, "
          f"Z.O.N.E {zone}, {time.time() - t0:.0f} s")


if __name__ == "__main__":
    main()
