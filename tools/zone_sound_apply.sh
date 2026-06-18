#!/usr/bin/env bash
# zone_sound_apply.sh - Pass 2 (apply) of weapon-sound normalisation (handoff,
# operator/container side: needs ffmpeg). Consumes the reviewed gain table and
# builds the deployable "ZONE Weapon Sounds" overlay mod.
#
# Per winner:
#  - group is an applied OUTLIER (status OUTLIER, gain_clamped != 0)
#       -> re-encode with a flat per-GROUP gain (volume=<g>dB). One gain for the
#          whole weapon/pool: preserves internal shot-vs-click dynamics.
#  - otherwise -> copy the ORIGINAL through unchanged (no re-encode, no quality
#    loss). Every winner is present so the overlay is self-complete (matters at
#    fork assembly when GAMMA source mods are omitted) - same philosophy as the
#    texture packager's passthrough.
#
# Usage:
#   zone_sound_apply.sh [--mods-root <dir>] [--winners <txt>] [--gain-table <tsv>]
#                       [--dry-run] [--only g1,g2,...] [--quality 7]
#     --only      restrict to these groups (the §7 3-weapon acceptance test)
#     --quality   libvorbis -q:a for re-encoded (gained) files (default 7 ~224k)
set -u
Z="/z/texture_upscale"
MODS="/c/S.T.A.L.K.E.R Gamma/mods"
WIN="$Z/zone_wpn_sounds_winners.txt"
GT="$Z/zone_sound_gain_table.tsv"
DEST="/c/S.T.A.L.K.E.R Gamma/mods/ZONE Weapon Sounds/gamedata/sounds/weapons"
SNDBASE="gamedata/sounds/weapons"
DRY=0; ONLY=""; Q="7"
while [ $# -gt 0 ]; do case "$1" in
  --mods-root) MODS="$2"; shift 2;;
  --winners) WIN="$2"; shift 2;;
  --gain-table) GT="$2"; shift 2;;
  --dest) DEST="$2"; shift 2;;
  --dry-run) DRY=1; shift;;
  --only) ONLY=",$(echo "$2" | tr ' ' ',')," ; shift 2;;
  --quality) Q="$2"; shift 2;;
  *) echo "unknown arg: $1"; exit 2;;
esac; done
[ "$DRY" -eq 1 ] || command -v ffmpeg >/dev/null || { echo "FATAL: ffmpeg not found"; exit 3; }
[ -f "$WIN" ] || { echo "FATAL: winners list not found: $WIN"; exit 3; }
[ -f "$GT" ]  || { echo "FATAL: gain table not found: $GT (run zone_sound_plan.sh)"; exit 3; }

is_shotpool() { case "$1" in _gunfire*|_boom*|_sd*|_cracks*) return 0;; *) return 1;; esac; }

# load applied gains from the gain table: OUTLIER rows with nonzero gain_clamped.
# GROUP-scope -> keyed by weapon dir; FILE-scope -> keyed by exact relpath.
declare -A GAIN_GROUP GAIN_FILE
ng=0; nf=0
while IFS=$'\t' read -r styp scope cls fire n ref mpk gain gc status mod; do
  [ "$status" = "OUTLIER" ] || continue
  awk "BEGIN{exit !($gc != 0)}" || continue
  case "$styp" in
    GROUP) GAIN_GROUP["$scope"]="$gc"; ng=$((ng+1));;
    FILE)  GAIN_FILE["$scope"]="$gc";  nf=$((nf+1));;
  esac
done < <(tail -n +2 "$GT")
echo "applied-gain: $ng weapon groups, $nf shot-pool files"

gained=0; passed=0; missing=0; skipped=0
> /tmp/zone_snd_missing.txt
while IFS=$'\t' read -r rel mod; do
  [ -n "$rel" ] || continue
  if [ "${rel%/*}" = "$rel" ]; then base="${rel%.ogg}"; group="${base%%_*}"; else group="${rel%%/*}"; fi
  if [ -n "$ONLY" ] && [ "${ONLY/,$group,/}" = "$ONLY" ]; then skipped=$((skipped+1)); continue; fi
  src="$MODS/$mod/$SNDBASE/$rel"
  if [ ! -f "$src" ]; then missing=$((missing+1)); echo "$src" >> /tmp/zone_snd_missing.txt; continue; fi
  dest="$DEST/$rel"
  if is_shotpool "$group"; then g="${GAIN_FILE[$rel]:-}"; else g="${GAIN_GROUP[$group]:-}"; fi
  if [ -n "$g" ]; then
    gained=$((gained+1))
    if [ "$DRY" -eq 0 ]; then
      mkdir -p "$(dirname "$dest")"
      ffmpeg -nostats -hide_banner -y -i "$src" -af "volume=${g}dB" -c:a libvorbis -q:a "$Q" "$dest" 2>/dev/null
    fi
  else
    passed=$((passed+1))
    if [ "$DRY" -eq 0 ]; then mkdir -p "$(dirname "$dest")"; cp -f "$src" "$dest"; fi
  fi
done < "$WIN"

echo "----"
echo "$([ "$DRY" -eq 1 ] && echo DRY-RUN || echo BUILT): gained(re-encoded) $gained  passthrough $passed  missing-src $missing  skipped(--only) $skipped"
[ "$missing" -gt 0 ] && echo "  missing sources -> /tmp/zone_snd_missing.txt"
[ "$DRY" -eq 0 ] && echo "-> $DEST"
exit 0
