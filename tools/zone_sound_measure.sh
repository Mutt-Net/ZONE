#!/usr/bin/env bash
# zone_sound_measure.sh - Pass 1 of the weapon-sound normalisation (handoff,
# operator/container side: needs ffmpeg + ffprobe).
#
# Measures every winning weapon-sound .ogg: integrated loudness (EBU R128 LUFS),
# true-peak (dBTP), duration. Emits a per-file TSV consumed by zone_sound_plan.sh.
# Writes NOTHING to the sounds - measurement only.
#
# Source of truth: SOUND_NORMALISATION_SPEC.md (Approach B, Oleh's baseline).
# Structural note: sounds/weapons/ holds BOTH per-weapon dirs (357, ak74, glock)
# AND shared layered pools (_gunfire, _sd, _boom, _cracks, _bolt, _dryfire,
# _rattle, _shared, generic). This pass classifies each so the plan step can
# treat loud shot-class groups and quiet mechanical-class pools differently
# (the spec's "do not flatten clicks to gunfire" trap).
#
# Usage:
#   zone_sound_measure.sh [--mods-root <dir>] [--winners <txt>] [--out <tsv>]
#     --mods-root  GAMMA mods dir (default: /c/S.T.A.L.K.E.R Gamma/mods)
#     --winners    winners list "relpath<TAB>mod" (default: $Z/zone_wpn_sounds_winners.txt)
#     --out        output TSV (default: $Z/zone_sound_measured.tsv)
#
# Output columns (TSV):
#   relpath  group  class  mod  lufs  tpk  dur  is_fire
#     class  = SHARED (pool) | WEAPON (per-weapon dir) | FLAT
#     is_fire= 1 if filename looks like a primary fire sound
set -u
Z="/z/texture_upscale"
MODS="/c/S.T.A.L.K.E.R Gamma/mods"
WIN="$Z/zone_wpn_sounds_winners.txt"
OUT="$Z/zone_sound_measured.tsv"
SNDBASE="gamedata/sounds/weapons"
while [ $# -gt 0 ]; do case "$1" in
  --mods-root) MODS="$2"; shift 2;;
  --winners)   WIN="$2";  shift 2;;
  --out)       OUT="$2";  shift 2;;
  *) echo "unknown arg: $1"; exit 2;;
esac; done

command -v ffmpeg  >/dev/null || { echo "FATAL: ffmpeg not found (run on the operator/container box)"; exit 3; }
command -v ffprobe >/dev/null || { echo "FATAL: ffprobe not found"; exit 3; }
[ -f "$WIN" ] || { echo "FATAL: winners list not found: $WIN"; exit 3; }

# group -> class. SHARED = layered pools shared across weapons; everything else
# is a per-weapon dir. Leading-underscore is the strong signal; a few non-_
# pools are listed explicitly.
is_shared() {
  case "$1" in
    _*) return 0;;
    generic|bolt|rattle|weapons|shared) return 0;;
    *) return 1;;
  esac
}
# fire-sound filename heuristic (primary shot, not mechanical/handling)
is_fire_name() {
  case "$1" in
    *shoot*|*_fire*|*_shot*|*gunfire*|*_boom*) return 0;;
    *) return 1;;
  esac
}

printf 'relpath\tgroup\tclass\tmod\tlufs\ttpk\tdur\tis_fire\n' > "$OUT"
n=0; ok=0; miss=0; silent=0
while IFS=$'\t' read -r rel mod; do
  [ -n "$rel" ] || continue
  n=$((n+1))
  src="$MODS/$mod/$SNDBASE/$rel"
  # group + class
  if [ "${rel%/*}" = "$rel" ]; then            # flat: weapon_event.ogg
    base="${rel%.ogg}"; group="${base%%_*}"; class="FLAT"
  else
    group="${rel%%/*}"; if is_shared "$group"; then class="SHARED"; else class="WEAPON"; fi
  fi
  fname="${rel##*/}"; if is_fire_name "$fname"; then isfire=1; else isfire=0; fi

  if [ ! -f "$src" ]; then
    miss=$((miss+1)); printf '%s\t%s\t%s\t%s\tNA\tNA\tNA\t%s\n' "$rel" "$group" "$class" "$mod" "$isfire" >> "$OUT"; continue
  fi
  # ebur128: integrated loudness (I:) + true peak (Peak:) from the end summary
  meas="$(ffmpeg -nostats -hide_banner -i "$src" -af ebur128=peak=true -f null - 2>&1)"
  lufs="$(printf '%s\n' "$meas" | awk '/^ *I:/{v=$2} END{print v}')"
  tpk="$( printf '%s\n' "$meas" | awk '/Peak:/{v=$2}  END{print v}')"
  dur="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$src" 2>/dev/null)"
  [ -n "$lufs" ] || lufs="NA"; [ -n "$tpk" ] || tpk="NA"; [ -n "$dur" ] || dur="NA"
  # -inf / -70 LUFS => silence, mark for skip downstream
  case "$lufs" in -inf|-70.0|-70) silent=$((silent+1)); lufs="SILENT";; esac
  ok=$((ok+1))
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$rel" "$group" "$class" "$mod" "$lufs" "$tpk" "$dur" "$isfire" >> "$OUT"
  [ $((n % 250)) -eq 0 ] && echo "  ...measured $n"
done < "$WIN"

echo "----"
echo "measured: $ok  missing-src: $miss  silent: $silent  total: $n"
echo "-> $OUT"
exit 0
