#!/usr/bin/env bash
# zone_texture_manifest.sh - resolve the ZONE texture set against MO2 load order.
#
# The pipeline sort pulls per-mod, so a texture path provided by N mods sits in
# the buckets N times - but only the load-order winner is served in-game.
# Upscaling the losers wastes GPU and recreates the conflict at high-res on
# redeploy. This emits the winner-per-path manifest so the grind processes only
# winners.
#
# MO2 modlist.txt: TOP = highest priority (verified this session - ZONE Core at
# line 1 overrode all conflicts). So the FIRST enabled mod (reading top-down)
# that provides a path wins; lower entries are losers.
#
# Outputs to the Z: share for the pipeline:
#   zone_texture_winners.txt   relpath <TAB> winning_mod
#   zone_texture_conflicts.txt relpath <TAB> winner <TAB> loser1,loser2,...

set -u
ml="/c/S.T.A.L.K.E.R Gamma/profiles/G.A.M.M.A/modlist.txt"
mods="/c/S.T.A.L.K.E.R Gamma/mods"
out="/z/texture_upscale"
win_file="$out/zone_texture_winners.txt"
con_file="$out/zone_texture_conflicts.txt"

declare -A winner       # relpath -> winning mod (first/highest-priority seen)
declare -A all_providers # relpath -> "mod1|mod2|..." in priority order

total_files=0
mods_scanned=0

# Read top-down (highest priority first). Strip CR.
while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"
  [[ "$line" == +* ]] || continue
  name="${line#+}"
  tdir="$mods/$name/gamedata/textures"
  [ -d "$tdir" ] || continue
  mods_scanned=$((mods_scanned+1))
  while IFS= read -r f; do
    rel="${f#"$tdir"/}"
    rel="${rel,,}"
    total_files=$((total_files+1))
    if [ -z "${winner[$rel]:-}" ]; then
      winner[$rel]="$name"
      all_providers[$rel]="$name"
    else
      all_providers[$rel]="${all_providers[$rel]}|$name"
    fi
  done < <(find "$tdir" -type f -iname "*.dds")
done < "$ml"

# Emit
: > "$win_file"; : > "$con_file"
unique=0; conflicts=0
for rel in "${!winner[@]}"; do
  printf '%s\t%s\n' "$rel" "${winner[$rel]}" >> "$win_file"
  unique=$((unique+1))
  IFS='|' read -ra prov <<< "${all_providers[$rel]}"
  if [ "${#prov[@]}" -gt 1 ]; then
    conflicts=$((conflicts+1))
    losers=$(IFS=,; echo "${prov[*]:1}")
    printf '%s\t%s\t%s\n' "$rel" "${winner[$rel]}" "$losers" >> "$con_file"
  fi
done

sort -o "$win_file" "$win_file"
sort -o "$con_file" "$con_file"

echo "=== ZONE texture manifest ==="
echo "enabled texture-mods scanned : $mods_scanned"
echo "total .dds across those mods  : $total_files"
echo "unique texture paths (WINNERS): $unique   <- upscale only these"
echo "conflicting paths             : $conflicts   (losers skipped)"
echo "redundant files avoided       : $((total_files - unique))"
echo "winners  -> $win_file"
echo "conflicts-> $con_file"
