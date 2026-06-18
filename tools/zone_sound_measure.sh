#!/usr/bin/env bash
# zone_sound_measure.sh - Pass 1 of the weapon-sound normalisation (handoff,
# operator/container side: needs ffmpeg). Measures every winning weapon-sound
# .ogg: integrated loudness (EBU R128 LUFS), true-peak (dBTP), duration. Emits a
# per-file TSV consumed by zone_sound_plan.sh. Writes NO audio - measurement only.
#
# Parallel + single-spawn: one ffmpeg per file (duration parsed from the same
# invocation's stderr, no separate ffprobe). Work is fanned across cores with
# xargs -P. CPU/IO-bound, NOT GPU - safe to run alongside the GPU upscaler.
#
# RESOURCE LIMITS: job count is cgroup-aware (reads the container's CPU
# allocation, not the host core count) and leaves ONE core free for the running
# upscaler by default. Override with --jobs N. This keeps the pass inside the
# box's current limits while the GPU grind continues.
#
# Source of truth: SOUND_NORMALISATION_SPEC.md (Approach B, Oleh's baseline §3a).
#
# Usage:
#   zone_sound_measure.sh [--mods-root <dir>] [--winners <txt>] [--out <tsv>] [--jobs N]
#
# Output columns (TSV):
#   relpath  group  class  mod  lufs  tpk  dur  is_fire
#     class  = SHARED (pool) | WEAPON (per-weapon dir) | FLAT
#     lufs   = integrated LUFS, or NA (unreadable) / SILENT (<= -70 LUFS)
set -u
Z="/z/texture_upscale"
MODS="/c/S.T.A.L.K.E.R Gamma/mods"
WIN="$Z/zone_wpn_sounds_winners.txt"
OUT="$Z/zone_sound_measured.tsv"
SNDBASE="gamedata/sounds/weapons"   # path under <mods-root>/<mod>/ to the sound; empty for a staged flat tree
JOBS=""
while [ $# -gt 0 ]; do case "$1" in
  --mods-root) MODS="$2"; shift 2;;
  --winners)   WIN="$2";  shift 2;;
  --out)       OUT="$2";  shift 2;;
  --jobs)      JOBS="$2"; shift 2;;
  --snd-base)  SNDBASE="$2"; shift 2;;   # set "" when reading a staged <mod>/<relpath> tree
  *) echo "unknown arg: $1"; exit 2;;
esac; done

command -v ffmpeg >/dev/null || { echo "FATAL: ffmpeg not found (run on the operator/container box)"; exit 3; }
[ -f "$WIN" ] || { echo "FATAL: winners list not found: $WIN"; exit 3; }

# Effective CPU budget: honour the cgroup quota (container limit), fall back to
# nproc, then leave one core for the upscaler. --jobs overrides outright.
detect_jobs() {
  local eff="" q p
  if [ -r /sys/fs/cgroup/cpu.max ]; then                       # cgroup v2
    read -r q p < /sys/fs/cgroup/cpu.max
    [ "$q" != "max" ] && [ "${p:-0}" -gt 0 ] && eff=$(( q / p ))
  elif [ -r /sys/fs/cgroup/cpu/cpu.cfs_quota_us ]; then        # cgroup v1
    q=$(cat /sys/fs/cgroup/cpu/cpu.cfs_quota_us 2>/dev/null)
    p=$(cat /sys/fs/cgroup/cpu/cpu.cfs_period_us 2>/dev/null)
    [ "${q:-0}" -gt 0 ] && [ "${p:-0}" -gt 0 ] && eff=$(( q / p ))
  fi
  { [ -z "$eff" ] || [ "$eff" -lt 1 ]; } && eff=$(nproc 2>/dev/null || echo 4)
  local j=$(( eff - 1 )); [ "$j" -lt 1 ] && j=1
  echo "$j"
}
[ -n "$JOBS" ] || JOBS=$(detect_jobs)

is_shared() { case "$1" in _*|generic|bolt|rattle|weapons|shared) return 0;; *) return 1;; esac; }
is_fire_name() { case "$1" in *shoot*|*_fire*|*_shot*|*gunfire*|*_boom*) return 0;; *) return 1;; esac; }
# native-exe path: convert MSYS /z/.. -> Z:\.. when running a Windows ffmpeg under
# Git Bash (cygpath present); on the Linux container cygpath is absent -> passthrough.
CYG=0; command -v cygpath >/dev/null 2>&1 && CYG=1
to_native() { if [ "${CYG:-0}" = 1 ]; then cygpath -w "$1"; else printf '%s' "$1"; fi; }

# worker: measure one "rel<TAB>mod" -> exactly one TSV line on stdout.
# A single-line write (<PIPE_BUF) to the shared pipe is atomic, so parallel
# workers never interleave a row.
measure_one() {
  local line="$1" rel mod src group class fname isfire meas lufs tpk dur
  rel="${line%%$'\t'*}"; mod="${line#*$'\t'}"
  [ -n "$rel" ] && [ "$rel" != "$line" ] || return 0
  if [ "${rel%/*}" = "$rel" ]; then local b="${rel%.ogg}"; group="${b%%_*}"; class="FLAT"
  else group="${rel%%/*}"; if is_shared "$group"; then class="SHARED"; else class="WEAPON"; fi; fi
  fname="${rel##*/}"; if is_fire_name "$fname"; then isfire=1; else isfire=0; fi
  src="$MODS/$mod${SNDBASE:+/$SNDBASE}/$rel"
  if [ ! -f "$src" ]; then
    printf '%s\t%s\t%s\t%s\tNA\tNA\tNA\t%s\n' "$rel" "$group" "$class" "$mod" "$isfire"; return 0
  fi
  meas="$(ffmpeg -nostats -hide_banner -i "$(to_native "$src")" -af ebur128=peak=true -f null - 2>&1)"
  lufs="$(printf '%s\n' "$meas" | awk '/^ *I:/{v=$2} END{print v}')"
  tpk="$( printf '%s\n' "$meas" | awk '/Peak:/{v=$2}  END{print v}')"
  dur="$(printf '%s\n' "$meas" | awk -F'Duration: ' '/Duration:/{split($2,a,","); split(a[1],t,":"); print t[1]*3600+t[2]*60+t[3]; exit}')"
  [ -n "$lufs" ] || lufs="NA"; [ -n "$tpk" ] || tpk="NA"; [ -n "$dur" ] || dur="NA"
  case "$lufs" in -inf|-70.0|-70) lufs="SILENT";; esac
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$rel" "$group" "$class" "$mod" "$lufs" "$tpk" "$dur" "$isfire"
}
export -f measure_one is_shared is_fire_name to_native
export MODS SNDBASE CYG

total=$(wc -l < "$WIN")
echo "measuring $total files with $JOBS parallel jobs (cgroup-aware, 1 core reserved for the upscaler)..."
printf 'relpath\tgroup\tclass\tmod\tlufs\ttpk\tdur\tis_fire\n' > "$OUT"
# NUL-delimited so xargs treats quotes/spaces/tabs literally (mod names contain
# apostrophes + spaces, e.g. "Oleh's ..."). Each item = one winner line w/ TAB.
tr '\n' '\0' < "$WIN" | xargs -0 -P"$JOBS" -I{} bash -c 'measure_one "$1"' _ {} >> "$OUT"

ok=$(( $(wc -l < "$OUT") - 1 ))
miss=$(awk -F'\t' 'NR>1 && $5=="NA"' "$OUT" | wc -l)
silent=$(awk -F'\t' 'NR>1 && $5=="SILENT"' "$OUT" | wc -l)
echo "----"
echo "rows: $ok / $total   unreadable/missing(NA): $miss   silent: $silent"
echo "-> $OUT"
exit 0
