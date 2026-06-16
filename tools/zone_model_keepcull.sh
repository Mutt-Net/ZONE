#!/usr/bin/env bash
# zone_model_keepcull.sh - draft keep/cull list for weapon models + animations.
#
# A mod "earns keep" by serving winners (files that survive load-order conflict
# resolution). A mod with 0 winners is fully overridden -> culling it changes
# nothing in-game (safe cull, the §6 long-tail trim). Few winners -> REVIEW
# (culling drops those specific models; Mutt's call per weapon).
set -u
out="/z/texture_upscale"
mw="$out/zone_wpn_models_winners.txt"
aw="$out/zone_wpn_anims_winners.txt"
ml="/c/S.T.A.L.K.E.R Gamma/profiles/G.A.M.M.A/modlist.txt"
mods="/c/S.T.A.L.K.E.R Gamma/mods"

declare -A win_m win_a total
# winners per mod
while IFS=$'\t' read -r _ m; do win_m["$m"]=$(( ${win_m["$m"]:-0}+1 )); done < "$mw"
while IFS=$'\t' read -r _ m; do win_a["$m"]=$(( ${win_a["$m"]:-0}+1 )); done < "$aw"
# total weapon-model/anim files per scanned mod
while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"; [[ "$line" == +* ]] || continue; name="${line#+}"
  n=0
  for sub in "meshes/dynamics/weapons" "meshes/anomaly_weapons"; do
    d="$mods/$name/gamedata/$sub"; [ -d "$d" ] || continue
    n=$(( n + $(find "$d" -type f \( -iname '*.ogf' -o -iname '*.omf' \) 2>/dev/null | wc -l) ))
  done
  [ "$n" -gt 0 ] && total["$name"]=$n
done < "$ml"

printf '%-58s %6s %6s %7s  %s\n' "MOD" "mdlW" "anmW" "files" "VERDICT"
printf '%.0s-' {1..90}; echo
for m in "${!total[@]}"; do
  mwc=${win_m["$m"]:-0}; awc=${win_a["$m"]:-0}; tot=${total["$m"]}; wsum=$((mwc+awc))
  if   [ "$wsum" -eq 0 ];   then v="CULL (0 winners - fully overridden)"
  elif [ "$wsum" -ge 50 ];  then v="KEEP (authority/major)"
  elif [ "$wsum" -ge 10 ];  then v="KEEP (specialist)"
  else                           v="REVIEW (few winners)"; fi
  printf '%-58.58s %6s %6s %7s  %s\n' "$m" "$mwc" "$awc" "$tot" "$v"
done | sort -t'(' -k1 | sort -rnk2
