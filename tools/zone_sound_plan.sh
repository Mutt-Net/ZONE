#!/usr/bin/env bash
# zone_sound_plan.sh - Pass 2 (planning) of weapon-sound normalisation.
# Pure awk, no ffmpeg: consumes the measured TSV and emits the gain table for
# review BEFORE any audio is touched. Re-run freely with different
# --tolerance / --ceiling; no re-measuring needed.
#
# Method (SOUND_NORMALISATION_SPEC.md, Approach B + the layered-pool reality §3a):
#  Three group classes, two gain granularities:
#   - WEAPON dirs          -> per-GROUP gain anchored on the group's fire sound
#                             (mixed shot+reload+mech; preserves internal dynamics).
#   - SHARED shot-pools     -> per-FILE gain toward baseline. _gunfire/_sd/_boom/
#     (_gunfire/_sd/_boom/   _cracks are pack-mixed single-class (all gunshots),
#      _cracks)              so per-file is safe AND is what closes the inter-pack
#                            jump (per-group merely shifts the pool). [Mutt 06-18]
#   - MECHANICAL pools      -> untouched (bolt/dryfire/rattle/shared/generic):
#                             pulling clicks toward gunfire is the §1 trap.
#  baseline = median reference across OLEH'S fire-class per-weapon groups.
#  An outlier (group ref, or shot-pool file) deviates > tolerance from baseline;
#  gain = baseline - level, clamped so true-peak <= ceiling after gain.
#
# Output (TSV): scope_type scope class fire n ref_lufs maxpk gain gain_clamped status mod
#   scope_type = GROUP (apply by weapon dir) | FILE (apply by exact relpath)
#
# Usage:
#   zone_sound_plan.sh [--in <tsv>] [--out <tsv>] [--tolerance 3.0] [--ceiling -1.0]
set -u
Z="/z/texture_upscale"
IN="$Z/zone_sound_measured.tsv"
OUT="$Z/zone_sound_gain_table.tsv"
TOL="3.0"; CEIL="-1.0"; MAXG="10.0"; EXPLB="6.0"
while [ $# -gt 0 ]; do case "$1" in
  --in) IN="$2"; shift 2;;
  --out) OUT="$2"; shift 2;;
  --tolerance) TOL="$2"; shift 2;;
  --ceiling) CEIL="$2"; shift 2;;
  --max-gain) MAXG="$2"; shift 2;;   # |gain| beyond this -> review-extreme (NOT auto-applied)
  --expl-boost) EXPLB="$2"; shift 2;; # flat boost (dB) for the explosive class over source
  *) echo "unknown arg: $1"; exit 2;;
esac; done
[ -f "$IN" ] || { echo "FATAL: measured TSV not found: $IN (run zone_sound_measure.sh first)"; exit 3; }

awk -v TOL="$TOL" -v CEIL="$CEIL" -v MAXG="$MAXG" -v EXPLB="$EXPLB" -v OUT="$OUT" '
# Explosive class: rockets/grenade-launchers + the _boom explosion pool. These are
# intentionally a LOUDER class than rifles and carry their own internal dynamics
# (_boom is distance-graded close->far). They are NOT normalised to the rifle
# baseline; instead the whole class gets a flat uniform boost over SOURCE, which
# raises impact while perfectly preserving distance/relative balance, and undoes
# the earlier mistaken cuts on rpg7/gp30. No peak clamp (explosions ship hot).
function is_expl(grp) {
  if (grp ~ /^_boom/) return 1
  if (grp=="rpg7" || grp=="rpg7_yang_prince" || grp=="gp25" || grp=="gp30" || grp=="grenade" || grp=="m203") return 1
  return 0
}
function med(arr, n,   i, t, j, m) {
  for (i=2;i<=n;i++){ t=arr[i]; j=i-1; while(j>=1 && arr[j]>t){arr[j+1]=arr[j];j--} arr[j+1]=t }
  if (n==0) return "NA"
  m=int((n+1)/2); if (n%2) return arr[m]; else return (arr[m]+arr[m+1])/2.0
}
function clampgain(g, mpk,   hr) {                # true-peak-aware, gain-only (never a limiter)
  if (g<=0 || mpk=="NA") return g                # cuts never clip; missing peak -> trust gain
  hr = CEIL+0 - (mpk+0)                           # headroom to the ceiling
  if (hr < 0)  return 0                           # already over ceiling: no boost, and no forced cut either
  if (g > hr)  return hr                          # cap the boost so the peak just reaches the ceiling
  return g
}
function decide(level, mpk,   d, g) {             # -> "status\tgain\tgain_clamped"
  if (level=="NA"||level=="SILENT") return "no-ref\t0.00\t0.00"
  d = baseline - (level+0)
  if (d <= TOL+0 && d >= -(TOL+0)) return "in-band\t0.00\t0.00"
  # |correction| beyond MAXG means the reference is not a credible fire sound
  # (loose fire-name match on a quiet/mechanical file, e.g. "shotgun" -> _shot).
  # Flag for manual review; do NOT auto-apply (gain_clamped 0). Loudness is the
  # ground truth - a real gunshot never needs +/-15 dB.
  if (d > MAXG+0 || d < -(MAXG+0)) return sprintf("review-extreme\t%.2f\t0.00", d)
  g=d; return sprintf("OUTLIER\t%.2f\t%.2f", g, clampgain(g,mpk))
}
BEGIN{ FS=OFS="\t" }
NR==1 { next }
{
  rel=$1; grp=$2; cls=$3; mod=$4; lufs=$5; tpk=$6; isfire=$8
  grp_cls[grp]=cls; grp_n[grp]++
  if (!(grp in grp_mod)) grp_mod[grp]=mod
  shot = (grp ~ /^_gunfire/ || grp ~ /^_boom/ || grp ~ /^_sd/ || grp ~ /^_cracks/)
  if (shot) grp_shot[grp]=1
  num = (lufs!="NA" && lufs!="SILENT")
  if (num) grp_lall[grp]= (grp in grp_lall? grp_lall[grp] " " : "") lufs
  if (num && isfire=="1") { grp_lfire[grp]= (grp in grp_lfire? grp_lfire[grp] " " : "") lufs; grp_hasfire[grp]=1 }
  if (tpk!="NA") { if (!(grp in grp_maxpk) || tpk+0 > grp_maxpk[grp]+0) grp_maxpk[grp]=tpk+0 }
  if (mod ~ /Oleh/) grp_oleh[grp]=1
  if (shot) { fc++; f_rel[fc]=rel; f_grp[fc]=grp; f_lufs[fc]=lufs; f_tpk[fc]=(tpk==""?"NA":tpk); f_mod[fc]=mod }
}
END{
  for (g in grp_n) {
    fire = (grp_hasfire[g] || grp_shot[g]) ? 1 : 0
    grp_fire[g]=fire
    ref="NA"
    if (g in grp_lfire) { n=split(grp_lfire[g],a," "); ref=med(a,n) }
    else if (g in grp_lall) { n=split(grp_lall[g],a," "); mx=a[1]; for(i=2;i<=n;i++) if(a[i]+0>mx+0) mx=a[i]; ref=mx }
    grp_ref[g]=ref
  }
  bn=0
  for (g in grp_n) if (grp_oleh[g] && grp_fire[g] && grp_cls[g]=="WEAPON" && grp_ref[g]!="NA") base_arr[++bn]=grp_ref[g]+0
  baseline = med(base_arr, bn)
  printf("baseline (median Oleh fire-class weapon ref): %s LUFS  (from %d groups)\n", baseline, bn) > "/dev/stderr"
  printf("tolerance: +/-%s LU   ceiling: %s dBTP\n", TOL, CEIL) > "/dev/stderr"

  print "scope_type\tscope\tclass\tfire\tn\tref_lufs\tmaxpk\tgain\tgain_clamped\tstatus\tmod" > OUT
  gout=0; fout=0; gmoved=0; fmoved=0
  # GROUP rows: WEAPON dirs (per-group gain) + mechanical/other (skip). Shot-pools
  # get a context header row (per-file-pool) then FILE rows below.
  for (g in grp_n) {
    cls=grp_cls[g]; mpk=(g in grp_maxpk?grp_maxpk[g]:"NA")
    if (is_expl(g)) {                              # explosive class: flat uniform boost, no clamp
      st=(EXPLB+0==0?"explosive-0":"explosive")
      printf("GROUP\t%s\t%s\tY\t%d\t%s\t%s\t%.2f\t%.2f\t%s\t%s\n", g, cls, grp_n[g], grp_ref[g], mpk, EXPLB+0, EXPLB+0, st, grp_mod[g]) >> OUT
      if (EXPLB+0!=0) eout++
      continue
    }
    if (grp_shot[g]) {
      printf("GROUP\t%s\t%s\tY\t%d\t%s\t%s\t0.00\t0.00\tper-file-pool\t%s\n", g, cls, grp_n[g], grp_ref[g], mpk, grp_mod[g]) >> OUT
      continue
    }
    if (!grp_fire[g]) { printf("GROUP\t%s\t%s\tN\t%d\t%s\t%s\t0.00\t0.00\tskip-mechanical\t%s\n", g, cls, grp_n[g], grp_ref[g], mpk, grp_mod[g]) >> OUT; continue }
    split(decide(grp_ref[g], mpk), d, "\t"); status=d[1]; gain=d[2]; gc=d[3]
    if (status=="OUTLIER") gout++; if (gc+0!=0) gmoved++
    printf("GROUP\t%s\t%s\tY\t%d\t%s\t%s\t%s\t%s\t%s\t%s\n", g, cls, grp_n[g], grp_ref[g], mpk, gain, gc, status, grp_mod[g]) >> OUT
  }
  # FILE rows: every shared shot-pool file, per-file gain toward baseline.
  # _boom is explosive-class (handled as one uniform GROUP above) -> skip here.
  for (i=1;i<=fc;i++) {
    if (is_expl(f_grp[i])) continue
    split(decide(f_lufs[i], f_tpk[i]), d, "\t"); status=d[1]; gain=d[2]; gc=d[3]
    if (status=="OUTLIER") fout++; if (gc+0!=0) fmoved++
    printf("FILE\t%s\t%s\tY\t1\t%s\t%s\t%s\t%s\t%s\t%s\n", f_rel[i], "SHARED", f_lufs[i], f_tpk[i], gain, gc, status, f_mod[i]) >> OUT
  }
  printf("weapon-group outliers: %d (moved %d)   shot-pool file outliers: %d (moved %d)\n", gout, gmoved, fout, fmoved) > "/dev/stderr"
  printf("explosive-class groups boosted +%s dB: %d\n", EXPLB, eout+0) > "/dev/stderr"
}
' "$IN"

echo "-> $OUT"
echo "review GROUP rows: awk -F'\\t' '\$1==\"GROUP\"' $OUT | sort -t\$'\\t' -k10,10 -k8,8g"
echo "review FILE  rows: awk -F'\\t' '\$1==\"FILE\" && \$10==\"OUTLIER\"' $OUT | wc -l"
exit 0
