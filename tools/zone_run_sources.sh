#!/usr/bin/env bash
# zone_run_sources.sh - emit the exact input list for each of the 3 upscale runs.
#
# Source for each run = winners (load-order deduped, ZONE-culled) INTERSECTED
# with that role's bucket. The per-mod buckets contain losers too; this keeps
# only bucket entries whose mod is the winner for that path. skip_fx/skip_ui
# are NOT run (stay native).
#
# Reads:  zone_texture_winners.txt (relpath<TAB>mod), buckets diffuse/seamless/normals
# Writes: zone_run_{diffuse,seamless,normals}.txt  (bucket-relative <mod>/<relpath>)
set -u
b="/z/texture_upscale"
win="$b/zone_texture_winners.txt"

declare -A winner
while IFS=$'\t' read -r rel mod; do winner["$rel"]="$mod"; done < "$win"

total_win=0
for bucket in diffuse seamless normals; do
  out="$b/zone_run_${bucket}.txt"; : > "$out"; kept=0; seen=0
  while IFS= read -r f; do
    seen=$((seen+1))
    sub="${f#"$b/$bucket/"}"        # <mod>/<relpath>
    mod="${sub%%/*}"               # first component
    rel="${sub#*/}"                # remainder
    rell="${rel,,}"
    if [ "${winner[$rell]:-}" = "$mod" ]; then
      printf '%s\n' "$sub" >> "$out"; kept=$((kept+1))
    fi
  done < <(find "$b/$bucket" -type f -iname '*.dds')
  sort -o "$out" "$out"
  printf '%-9s bucket=%-6s winners=%-6s -> %s\n' "$bucket" "$seen" "$kept" "$out"
  total_win=$((total_win+kept))
done
echo "----"
echo "total files across the 3 runs: $total_win"
