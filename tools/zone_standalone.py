#!/usr/bin/env python3
"""zone_standalone.py - bake the active MO2 profile into a standalone gamedata.

The fork currently lives as an MO2 overlay (ZONE Core + ~400 enabled GAMMA mods
on base Anomaly). This resolves that overlay's priority order into a single real
`gamedata`, the runbook §3 standalone:  base Anomaly + owned ZONE + curated KEEP
assets + engine fork, GAMMA's replaced scripts simply absent.

MO2 priority: modlist top = HIGHEST (wins). So the highest-priority mod that ships
a given file owns it; ZONE Core (near top) wins over the GAMMA asset mods.

  --manifest         dry run: merged file count, total size, conflict count, by-mod
                     breakdown. No writes. Run this first.
  --build TARGET     robocopy each enabled mod's gamedata into TARGET\\gamedata in
                     reverse-priority order (low first, high last/overwrites).
                     Does NOT copy the base install - do that separately (it's a
                     plain copy of the Anomaly dir minus tools\\_unpacked*).
"""
import argparse, os, subprocess, sys
from collections import defaultdict

D_PROFILE = r"B:/Z.O.N.E/zone_profile_f6_modlist.txt"
D_MODS    = r"C:/S.T.A.L.K.E.R Gamma/mods"

def enabled_in_priority(profile):
    """Return enabled mods, HIGHEST priority first (modlist top = highest)."""
    out = []
    for l in open(profile, encoding="utf-8", errors="replace"):
        l = l.rstrip("\n")
        if l.startswith("+") and "_separator" not in l:
            out.append(l[1:].rstrip())
    return out  # modlist order = high->low

def resolve(mods, enabled):
    """relpath(lower) -> (winning_mod, real_relpath, size). Highest priority wins."""
    merged = {}
    contrib = defaultdict(lambda: [0, 0])   # mod -> [winning_files, winning_bytes]
    conflicts = 0
    for m in enabled:                       # high -> low
        gd = os.path.join(mods, m, "gamedata")
        if not os.path.isdir(gd): continue
        for dp, _, files in os.walk(gd):
            rel = os.path.relpath(dp, gd).replace("\\", "/")
            for f in files:
                rp = (f if rel == "." else rel + "/" + f)
                key = rp.lower()
                if key in merged:
                    conflicts += 1          # a lower-priority mod also has it (loses)
                    continue
                try: sz = os.path.getsize(os.path.join(dp, f))
                except OSError: sz = 0
                merged[key] = (m, rp, sz)
                contrib[m][0] += 1
                contrib[m][1] += sz
    return merged, contrib, conflicts

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", default=D_PROFILE)
    ap.add_argument("--mods", default=D_MODS)
    ap.add_argument("--manifest", action="store_true")
    ap.add_argument("--build", metavar="TARGET")
    a = ap.parse_args()

    enabled = enabled_in_priority(a.profile)
    print(f"{len(enabled)} enabled mods (highest priority first)\n")

    if a.manifest:
        merged, contrib, conflicts = resolve(a.mods, enabled)
        total = sum(v[2] for v in merged.values())
        print(f"merged gamedata: {len(merged):,} files, {total/1e9:.2f} GB")
        print(f"overridden (lower-priority files that lose): {conflicts:,}")
        print(f"\ntop 15 contributors (winning files / GB):")
        for m, (n, b) in sorted(contrib.items(), key=lambda x: -x[1][1])[:15]:
            print(f"  {b/1e9:6.2f} GB  {n:6,}  {m[:50]}")
        return

    if a.build:
        tgt_gd = os.path.join(a.build, "gamedata")
        os.makedirs(tgt_gd, exist_ok=True)
        # robocopy each mod, REVERSE priority (low first) so high overwrites
        order = list(reversed(enabled))
        print(f"building {tgt_gd} from {len(order)} mods (low->high priority)...")
        for i, m in enumerate(order, 1):
            src = os.path.join(a.mods, m, "gamedata")
            if not os.path.isdir(src): continue
            print(f"  [{i}/{len(order)}] {m[:55]}")
            subprocess.run(["robocopy", src, tgt_gd, "/E", "/NFL", "/NDL",
                            "/NJH", "/NJS", "/NP", "/R:1", "/W:1"],
                           stdout=subprocess.DEVNULL)
        print("done. Now copy the base Anomaly install + engine, point user.ltx, boot.")
        return

    ap.error("pick --manifest or --build TARGET")

if __name__ == "__main__":
    main()
