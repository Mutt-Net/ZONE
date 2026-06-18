#!/usr/bin/env bash
# zone_sound_apply.sh - Pass 2 (apply) of weapon-sound normalisation (handoff,
# operator/container side: needs ffmpeg). Consumes the reviewed gain table and
# builds the deployable "ZONE Weapon Sounds" overlay mod.
#
# Two scopes from the gain table:
#  - GROUP rows -> per-weapon-dir gain (mixed shot+reload+mech; one gain keeps
#    internal dynamics).
#  - FILE rows  -> per-file gain for shared shot-pools (_gunfire/_sd/_boom/
#    _cracks): pack-mixed single-class, so each body is levelled individually
#    toward baseline (what actually closes the inter-pack jump). [Mutt 06-18]
#  Everything else -> the ORIGINAL is copied through unchanged (no re-encode, no
#  quality loss), so the overlay is self-complete for fork assembly.
#
# Two phases: (A) serial resolution -> a worklist of action/src/dest (cheap, map
# lookups only); (B) parallel execution -> ffmpeg-gain or cp, fanned across cores.
#
# RESOURCE LIMITS: phase-B job count is cgroup-aware and leaves one core for the
# running upscaler by default. Override with --jobs N.
#
# Usage:
#   zone_sound_apply.sh [--mods-root <dir>] [--winners <txt>] [--gain-table <tsv>]
#                       [--dest <dir>] [--dry-run] [--only g1,g2,...]
#                       [--quality 7] [--jobs N]
#     --only      restrict to these groups (the §7 3-weapon acceptance test)
#     --quality   libvorbis -q:a for re-encoded (gained) files (default 7 ~224k)
set -u
Z="/z/texture_upscale"
MODS="/c/S.T.A.L.K.E.R Gamma/mods"
WIN="$Z/zone_wpn_sounds_winners.txt"
GT="$Z/zone_sound_gain_table.tsv"
DEST="/c/S.T.A.L.K.E.R Gamma/mods/ZONE Weapon Sounds/gamedata/sounds/weapons"
SNDBASE="gamedata/sounds/weapons"   # empty for a staged flat <mod>/<relpath> tree
DRY=0; ONLY=""; Q="7"; JOBS=""
while [ $# -gt 0 ]; do case "$1" in
  --mods-root) MODS="$2"; shift 2;;
  --winners) WIN="$2"; shift 2;;
  --gain-table) GT="$2"; shift 2;;
  --dest) DEST="$2"; shift 2;;
  --dry-run) DRY=1; shift;;
  --only) ONLY=",$(echo "$2" | tr ' ' ',')," ; shift 2;;
  --quality) Q="$2"; shift 2;;
  --jobs) JOBS="$2"; shift 2;;
  --snd-base) SNDBASE="$2"; shift 2;;
  *) echo "unknown arg: $1"; exit 2;;
esac; done
[ "$DRY" -eq 1 ] || command -v ffmpeg >/dev/null || { echo "FATAL: ffmpeg not found"; exit 3; }
[ -f "$WIN" ] || { echo "FATAL: winners list not found: $WIN"; exit 3; }
[ -f "$GT" ]  || { echo "FATAL: gain table not found: $GT (run zone_sound_plan.sh)"; exit 3; }

detect_jobs() {
  local eff="" q p
  if [ -r /sys/fs/cgroup/cpu.max ]; then
    read -r q p < /sys/fs/cgroup/cpu.max
    [ "$q" != "max" ] && [ "${p:-0}" -gt 0 ] && eff=$(( q / p ))
  elif [ -r /sys/fs/cgroup/cpu/cpu.cfs_quota_us ]; then
    q=$(cat /sys/fs/cgroup/cpu/cpu.cfs_quota_us 2>/dev/null)
    p=$(cat /sys/fs/cgroup/cpu/cpu.cfs_period_us 2>/dev/null)
    [ "${q:-0}" -gt 0 ] && [ "${p:-0}" -gt 0 ] && eff=$(( q / p ))
  fi
  { [ -z "$eff" ] || [ "$eff" -lt 1 ]; } && eff=$(nproc 2>/dev/null || echo 4)
  local j=$(( eff - 1 )); [ "$j" -lt 1 ] && j=1
  echo "$j"
}
[ -n "$JOBS" ] || JOBS=$(detect_jobs)

# per-file shot-pools (NOT _boom: it is explosive-class, normalised as one uniform GROUP)
is_shotpool() { case "$1" in _gunfire*|_sd*|_cracks*) return 0;; *) return 1;; esac; }
CYG=0; command -v cygpath >/dev/null 2>&1 && CYG=1
to_native() { if [ "${CYG:-0}" = 1 ]; then cygpath -w "$1"; else printf '%s' "$1"; fi; }

# load applied gains: OUTLIER rows with nonzero gain_clamped. GROUP-scope -> keyed
# by weapon dir; FILE-scope -> keyed by exact relpath.
declare -A GAIN_GROUP GAIN_FILE
ng=0; nf=0
while IFS=$'\t' read -r styp scope cls fire n ref mpk gain gc status mod; do
  case "$status" in OUTLIER|explosive) ;; *) continue;; esac
  awk "BEGIN{exit !($gc != 0)}" || continue
  case "$styp" in
    GROUP) GAIN_GROUP["$scope"]="$gc"; ng=$((ng+1));;
    FILE)  GAIN_FILE["$scope"]="$gc";  nf=$((nf+1));;
  esac
done < <(tail -n +2 "$GT")
echo "applied-gain: $ng weapon groups, $nf shot-pool files"

# ---- Phase A: resolve every winner to an action (serial, fast) ----
WL="$(mktemp)"; > /tmp/zone_snd_missing.txt
gained=0; passed=0; missing=0; skipped=0
while IFS=$'\t' read -r rel mod; do
  [ -n "$rel" ] || continue
  if [ "${rel%/*}" = "$rel" ]; then base="${rel%.ogg}"; group="${base%%_*}"; else group="${rel%%/*}"; fi
  if [ -n "$ONLY" ] && [ "${ONLY/,$group,/}" = "$ONLY" ]; then skipped=$((skipped+1)); continue; fi
  src="$MODS/$mod${SNDBASE:+/$SNDBASE}/$rel"
  if [ ! -f "$src" ]; then missing=$((missing+1)); echo "$src" >> /tmp/zone_snd_missing.txt; continue; fi
  if is_shotpool "$group"; then g="${GAIN_FILE[$rel]:-}"; else g="${GAIN_GROUP[$group]:-}"; fi
  if [ -n "$g" ]; then gained=$((gained+1)); printf '%s\t%s\t%s\n' "$g" "$src" "$DEST/$rel" >> "$WL"
  else passed=$((passed+1)); printf 'COPY\t%s\t%s\n' "$src" "$DEST/$rel" >> "$WL"; fi
done < "$WIN"

# ---- Phase B: execute the worklist in parallel (ffmpeg-gain or cp) ----
if [ "$DRY" -eq 0 ]; then
  echo "building with $JOBS parallel jobs (cgroup-aware, 1 core reserved for the upscaler)..."
  apply_one() {
    local act src dest
    IFS=$'\t' read -r act src dest <<<"$1"
    mkdir -p "$(dirname "$dest")"
    if [ "$act" = "COPY" ]; then cp -f "$src" "$dest"
    else ffmpeg -nostats -hide_banner -y -i "$(to_native "$src")" -af "volume=${act}dB" -c:a libvorbis -q:a "$ZQ" "$(to_native "$dest")" 2>/dev/null; fi
  }
  export -f apply_one to_native; export ZQ="$Q" CYG
  # NUL-delimited (paths contain apostrophes/spaces); each item = action<TAB>src<TAB>dest
  tr '\n' '\0' < "$WL" | xargs -0 -P"$JOBS" -I{} bash -c 'apply_one "$1"' _ {}
fi
rm -f "$WL"

echo "----"
echo "$([ "$DRY" -eq 1 ] && echo DRY-RUN || echo BUILT): gained(re-encoded) $gained  passthrough $passed  missing-src $missing  skipped(--only) $skipped"
[ "$missing" -gt 0 ] && echo "  missing sources -> /tmp/zone_snd_missing.txt"
[ "$DRY" -eq 0 ] && echo "-> $DEST"
exit 0
