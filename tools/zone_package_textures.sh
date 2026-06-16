#!/usr/bin/env bash
# zone_package_textures.sh - assemble the upscaled textures into a deployable
# "ZONE Textures" MO2 mod.
#
# Driven by the run-source lists (zone_run_{diffuse,seamless,normals}.txt), each
# line "<modname>/<relpath>". The engine resolves textures by <relpath> (no mod
# prefix), and winners are already dedup'd by relpath, so packaging = strip the
# <modname>/ prefix and place the upscaled file at:
#     ZONE Textures/gamedata/textures/<relpath>
#
# Usage:
#   zone_package_textures.sh --src <upscaled-output-root> [--dry-run]
#     --src     root holding upscaled output mirroring <modname>/<relpath>
#               (dry-run can point at the input buckets to validate the logic)
#   --dry-run   report counts/collisions/size, copy nothing
#
# The pipeline is assumed to mirror the input bucket layout
# (<root>/<modname>/<relpath>); if the real output differs, only the src->file
# join below needs adjusting.
set -u
Z="/z/texture_upscale"
DEST="/c/S.T.A.L.K.E.R Gamma/mods/ZONE Textures/gamedata/textures"
SRC=""; DRY=0
while [ $# -gt 0 ]; do case "$1" in
  --src) SRC="$2"; shift 2;;
  --dry-run) DRY=1; shift;;
  *) echo "unknown arg: $1"; exit 2;;
esac; done
[ -n "$SRC" ] || { echo "need --src <root>"; exit 2; }

declare -A dest_seen   # relpath -> source list (collision detection)
total=0; missing=0; collisions=0; bytes=0
> /tmp/zone_pkg_missing.txt; > /tmp/zone_pkg_collisions.txt

for list in diffuse seamless normals; do
  f="$Z/zone_run_${list}.txt"; [ -f "$f" ] || { echo "missing run list: $f"; continue; }
  cnt=0
  while IFS= read -r sub; do          # sub = <modname>/<relpath>
    rel="${sub#*/}"                    # strip first component (modname)
    src="$SRC/$list/$sub"              # <root>/<bucket>/<modname>/<relpath>
    if [ -n "${dest_seen[$rel]:-}" ]; then
      collisions=$((collisions+1)); echo "$rel  <-  $sub  (already from ${dest_seen[$rel]})" >> /tmp/zone_pkg_collisions.txt; continue
    fi
    dest_seen[$rel]="$list"
    if [ ! -f "$src" ]; then missing=$((missing+1)); echo "$src" >> /tmp/zone_pkg_missing.txt; continue; fi
    bytes=$(( bytes + $(stat -c%s "$src") ))
    cnt=$((cnt+1)); total=$((total+1))
    if [ "$DRY" -eq 0 ]; then
      d="$DEST/$rel"; mkdir -p "$(dirname "$d")"; cp -f "$src" "$d"
    fi
  done < "$f"
  printf '  %-9s %s files\n' "$list" "$cnt"
done

echo "----"
echo "$([ "$DRY" -eq 1 ] && echo DRY-RUN || echo PACKAGED): $total files, $(( bytes/1024/1024 )) MB"
if [ "$missing" -gt 0 ]; then echo "MISSING from src: $missing (see /tmp/zone_pkg_missing.txt) - not yet upscaled?"; fi
if [ "$collisions" -gt 0 ]; then echo "COLLISIONS: $collisions (see /tmp/zone_pkg_collisions.txt)"; else echo "collisions: 0 (clean - winners dedup held)"; fi
if [ "$DRY" -eq 0 ]; then echo "-> $DEST"; fi
exit 0
