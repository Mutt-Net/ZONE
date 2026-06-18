#!/usr/bin/env bash
# zone_stage_sounds.sh - stage the winning weapon-sound .ogg files out of their
# scattered GAMMA mod folders into one flat tree the upscale/measure box reads
# from (mirrors how textures were staged under Z:\texture_upscale). Eliminates
# 5,160 random small-file reads across the mod stack during the measure pass.
#
# Layout: <stage-root>/<mod>/<relpath>   (flat: run measure/apply with --snd-base "")
#
# Usage:
#   zone_stage_sounds.sh [--mods-root <dir>] [--winners <txt>] [--stage <dir>] [--dry-run]
set -u
Z="/z/texture_upscale"
MODS="/c/S.T.A.L.K.E.R Gamma/mods"
WIN="$Z/zone_wpn_sounds_winners.txt"
STAGE="$Z/wpn_sounds"
SNDBASE="gamedata/sounds/weapons"
DRY=0
while [ $# -gt 0 ]; do case "$1" in
  --mods-root) MODS="$2"; shift 2;;
  --winners) WIN="$2"; shift 2;;
  --stage) STAGE="$2"; shift 2;;
  --dry-run) DRY=1; shift;;
  *) echo "unknown arg: $1"; exit 2;;
esac; done
[ -f "$WIN" ] || { echo "FATAL: winners list not found: $WIN"; exit 3; }

total=0; copied=0; missing=0; bytes=0; skipped=0
> /tmp/zone_stage_missing.txt
while IFS=$'\t' read -r rel mod; do
  [ -n "$rel" ] || continue
  total=$((total+1))
  src="$MODS/$mod/$SNDBASE/$rel"
  dest="$STAGE/$mod/$rel"
  if [ ! -f "$src" ]; then missing=$((missing+1)); echo "$src" >> /tmp/zone_stage_missing.txt; continue; fi
  if [ -f "$dest" ] && [ "$(stat -c%s "$src")" = "$(stat -c%s "$dest")" ]; then skipped=$((skipped+1)); continue; fi  # already staged
  bytes=$(( bytes + $(stat -c%s "$src") ))
  copied=$((copied+1))
  if [ "$DRY" -eq 0 ]; then mkdir -p "$(dirname "$dest")"; cp -f "$src" "$dest"; fi
done < "$WIN"

echo "----"
echo "$([ "$DRY" -eq 1 ] && echo DRY-RUN || echo STAGED): $copied copied, $skipped already-staged, $(( bytes/1024/1024 )) MB  (of $total winners)"
[ "$missing" -gt 0 ] && echo "MISSING sources: $missing (see /tmp/zone_stage_missing.txt)"
[ "$DRY" -eq 0 ] && echo "-> $STAGE"
exit 0
