#!/usr/bin/env bash
# zone_asset_manifest.sh - generalized load-order winner/conflict resolver for
# any asset class (textures/meshes/sounds). Same logic as the texture resolver:
# walk enabled mods top-down (MO2 top = highest priority = winner), first
# provider of each relpath wins; lower entries are losers (overridden in-game).
#
# Usage: zone_asset_manifest.sh <label> <gamedata-subdir> <ext1[,ext2,...]>
#   e.g. zone_asset_manifest.sh wpn_models meshes/dynamics/weapons ogf
#        zone_asset_manifest.sh wpn_sounds sounds/weapons ogg
# Writes Z:\texture_upscale\zone_<label>_{winners,conflicts}.txt + prints stats.
set -u
label="$1"; subdir="$2"; exts="$3"
ml="/c/S.T.A.L.K.E.R Gamma/profiles/G.A.M.M.A/modlist.txt"
mods="/c/S.T.A.L.K.E.R Gamma/mods"
out="/z/texture_upscale"
win_file="$out/zone_${label}_winners.txt"
con_file="$out/zone_${label}_conflicts.txt"

# build find -iname expr from comma list
find_expr=(); IFS=',' read -ra E <<< "$exts"
for e in "${E[@]}"; do find_expr+=( -o -iname "*.$e" ); done
find_expr=("${find_expr[@]:1}")  # drop leading -o

declare -A winner all_prov
total=0; scanned=0
declare -A mod_unique  # winning mod -> count of paths it wins (provider ranking)

while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"; [[ "$line" == +* ]] || continue
  name="${line#+}"; dir="$mods/$name/gamedata/$subdir"
  [ -d "$dir" ] || continue
  scanned=$((scanned+1))
  while IFS= read -r f; do
    rel="${f#"$dir"/}"; rel="${rel,,}"; total=$((total+1))
    if [ -z "${winner[$rel]:-}" ]; then
      winner[$rel]="$name"; all_prov[$rel]="$name"
      mod_unique[$name]=$(( ${mod_unique[$name]:-0} + 1 ))
    else
      all_prov[$rel]="${all_prov[$rel]}|$name"
    fi
  done < <(find "$dir" -type f \( "${find_expr[@]}" \))
done < "$ml"

: > "$win_file"; : > "$con_file"; uniq=0; conf=0
for rel in "${!winner[@]}"; do
  printf '%s\t%s\n' "$rel" "${winner[$rel]}" >> "$win_file"; uniq=$((uniq+1))
  IFS='|' read -ra p <<< "${all_prov[$rel]}"
  if [ "${#p[@]}" -gt 1 ]; then conf=$((conf+1)); losers=$(IFS=,; echo "${p[*]:1}")
    printf '%s\t%s\t%s\n' "$rel" "${winner[$rel]}" "$losers" >> "$con_file"; fi
done
sort -o "$win_file" "$win_file"; sort -o "$con_file" "$con_file"

echo "=== ZONE $label manifest ($subdir, *.{$exts}) ==="
echo "mods scanned     : $scanned"
echo "total files      : $total"
echo "unique (winners) : $uniq"
echo "conflicts        : $conf"
echo "redundant avoided: $((total-uniq))"
echo "--- top 12 providers (by winning files) ---"
for m in "${!mod_unique[@]}"; do printf '%6d  %s\n' "${mod_unique[$m]}" "$m"; done | sort -rn | head -12
echo "winners -> $win_file ; conflicts -> $con_file"
