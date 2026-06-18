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
SRC=""; DRY=0; BUCKETS="diffuse seamless normals"; NOPASS=0
while [ $# -gt 0 ]; do case "$1" in
  --src) SRC="$2"; shift 2;;
  --dry-run) DRY=1; shift;;
  --buckets) BUCKETS="$(echo "$2" | tr ',' ' ')"; shift 2;;   # subset, e.g. "diffuse,seamless"
  --no-passthrough) NOPASS=1; shift;;                         # error on un-upscaled instead of falling back
  *) echo "unknown arg: $1"; exit 2;;
esac; done
[ -n "$SRC" ] || { echo "need --src <root>"; exit 2; }

# A winner is self-complete in the ZONE Textures mod whether or not it was
# upscaled: files that were already 2k/4k get skipped by the upscaler, so when
# the upscaled copy is absent we pass through the ORIGINAL from the input bucket
# ($Z/<bucket>/<modname>/<relpath>). Critical for fork assembly, where GAMMA's
# source mods are omitted and this overlay must stand alone. --no-passthrough
# disables this (treat un-upscaled as MISSING) for verifying a run's coverage.

declare -A dest_seen   # relpath -> source list (collision detection)
total=0; missing=0; collisions=0; passthru=0; bytes=0; skipexist=0
> /tmp/zone_pkg_missing.txt; > /tmp/zone_pkg_collisions.txt; > /tmp/zone_pkg_passthrough.txt

for list in $BUCKETS; do
  f="$Z/zone_run_${list}.txt"; [ -f "$f" ] || { echo "missing run list: $f"; continue; }
  cnt=0
  while IFS= read -r sub; do          # sub = <modname>/<relpath>
    rel="${sub#*/}"                    # strip first component (modname)
    src="$SRC/$list/$sub"              # upscaled: <root>/<bucket>/<modname>/<relpath>
    if [ -n "${dest_seen[$rel]:-}" ]; then
      collisions=$((collisions+1)); echo "$rel  <-  $sub  (already from ${dest_seen[$rel]})" >> /tmp/zone_pkg_collisions.txt; continue
    fi
    dest_seen[$rel]="$list"
    # Upscaled file usable only if it exists AND is a plausible DDS (>=148 bytes:
    # magic+header+DXT10). A 0-byte/truncated upscale (failed pipeline output, e.g.
    # LogoAMCM.dds) must NOT be shipped - the engine FATALs on it. Fall back to the
    # original, which loads fine (it did in stock GAMMA).
    srcsz=$( [ -f "$src" ] && stat -c%s "$src" || echo 0 )
    if [ "$srcsz" -lt 148 ]; then
      orig="$Z/$list/$sub"             # original passthrough from input bucket
      if [ "$NOPASS" -eq 0 ] && [ "$( [ -f "$orig" ] && stat -c%s "$orig" || echo 0 )" -ge 148 ]; then
        src="$orig"; passthru=$((passthru+1)); echo "$rel  (upscale was ${srcsz}B)" >> /tmp/zone_pkg_passthrough.txt
      else
        missing=$((missing+1)); echo "$src  (${srcsz}B, no valid original)" >> /tmp/zone_pkg_missing.txt; continue
      fi
    fi
    fsz=$(stat -c%s "$src")
    bytes=$(( bytes + fsz ))
    cnt=$((cnt+1)); total=$((total+1))
    d="$DEST/$rel"
    # idempotent: a dest already at the final source size is correct -> skip the
    # copy. Makes the packager resumable (re-run only fills gaps / fixes empties)
    # instead of re-copying tens of GB.
    if [ "$DRY" -eq 0 ] && [ -f "$d" ] && [ "$(stat -c%s "$d")" = "$fsz" ]; then
      skipexist=$((skipexist+1)); continue
    fi
    if [ "$DRY" -eq 0 ]; then
      # copy-to-temp + atomic rename: a dest .dds is never a half-written stub,
      # so launching the game mid-package can't read a 0-byte/truncated texture
      # (the LogoAMCM.dds D3DX11 FATAL class).
      mkdir -p "$(dirname "$d")"
      cp -f "$src" "$d.zpart" && mv -f "$d.zpart" "$d"
    fi
  done < "$f"
  printf '  %-9s %s files\n' "$list" "$cnt"
done

echo "----"
echo "$([ "$DRY" -eq 1 ] && echo DRY-RUN || echo PACKAGED): $total files, $(( bytes/1024/1024 )) MB"
if [ "$skipexist" -gt 0 ]; then echo "already-present (idempotent skip): $skipexist"; fi
if [ "$passthru" -gt 0 ]; then echo "passthrough (original copied, upscale missing/empty): $passthru (see /tmp/zone_pkg_passthrough.txt)"; fi
if [ "$missing" -gt 0 ]; then echo "MISSING (no upscale AND no original): $missing (see /tmp/zone_pkg_missing.txt)"; fi
if [ "$collisions" -gt 0 ]; then echo "COLLISIONS: $collisions (see /tmp/zone_pkg_collisions.txt)"; else echo "collisions: 0 (clean - winners dedup held)"; fi
if [ "$DRY" -eq 0 ]; then echo "-> $DEST"; fi
exit 0
