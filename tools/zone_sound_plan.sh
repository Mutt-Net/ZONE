#!/usr/bin/env bash
# zone_sound_plan.sh - Pass 2 (planning) of weapon-sound normalisation.
# Pure awk, no ffmpeg: consumes the measured TSV and emits the per-GROUP gain
# table for review BEFORE any audio is touched. Re-run freely with different
# --tolerance / --ceiling; no re-measuring needed.
#
# Method (SOUND_NORMALISATION_SPEC.md, Approach B + the layered-pool reality):
#  - A group is FIRE-class if it contains a fire sound, or is a shared shot pool
#    (_gunfire/_boom/_sd/_cracks). Only fire-class groups are candidates for
#    gain. MECHANICAL-class groups (bolt/dryfire/rattle/handling-only) are left
#    untouched -> this is the "don't flatten clicks up to gunfire" guard.
#  - reference(group) = median LUFS of its fire sounds (fallback: loudest file).
#  - baseline = median reference across OLEH'S fire-class per-weapon groups
#    (the priority winner / reference pack).
#  - A fire-class group is an OUTLIER if |reference - baseline| > tolerance;
#    its gain = baseline - reference, clamped so no file's true-peak exceeds the
#    ceiling after gain. Non-outliers -> gain 0.
#
# Usage:
#   zone_sound_plan.sh [--in <tsv>] [--out <tsv>] [--tolerance 3.0] [--ceiling -1.0]
set -u
Z="/z/texture_upscale"
IN="$Z/zone_sound_measured.tsv"
OUT="$Z/zone_sound_gain_table.tsv"
TOL="3.0"; CEIL="-1.0"
while [ $# -gt 0 ]; do case "$1" in
  --in) IN="$2"; shift 2;;
  --out) OUT="$2"; shift 2;;
  --tolerance) TOL="$2"; shift 2;;
  --ceiling) CEIL="$2"; shift 2;;
  *) echo "unknown arg: $1"; exit 2;;
esac; done
[ -f "$IN" ] || { echo "FATAL: measured TSV not found: $IN (run zone_sound_measure.sh first)"; exit 3; }

awk -v TOL="$TOL" -v CEIL="$CEIL" -v OUT="$OUT" '
function med(arr, n,   i, t, j, m) {            # median of arr[1..n] (sorts in place)
  for (i=2;i<=n;i++){ t=arr[i]; j=i-1; while(j>=1 && arr[j]>t){arr[j+1]=arr[j];j--} arr[j+1]=t }
  if (n==0) return "NA"
  m=int((n+1)/2); if (n%2) return arr[m]; else return (arr[m]+arr[m+1])/2.0
}
BEGIN{ FS=OFS="\t" }
NR==1 { next }                                  # header
{
  rel=$1; grp=$2; cls=$3; mod=$4; lufs=$5; tpk=$6; isfire=$8
  grp_cls[grp]=cls; grp_n[grp]++
  if (!(grp in grp_mod)) grp_mod[grp]=mod
  # is this group a shared shot pool? (fire-class even w/o a fire-named file)
  if (grp ~ /^_gunfire/ || grp ~ /^_boom/ || grp ~ /^_sd/ || grp ~ /^_cracks/) grp_shotpool[grp]=1
  num = (lufs!="NA" && lufs!="SILENT")
  if (num) { grp_lall[grp]= (grp in grp_lall? grp_lall[grp] " " : "") lufs }
  if (num && isfire=="1") { grp_lfire[grp]= (grp in grp_lfire? grp_lfire[grp] " " : "") lufs; grp_hasfire[grp]=1 }
  if (tpk!="NA") { if (!(grp in grp_maxpk) || tpk+0 > grp_maxpk[grp]+0) grp_maxpk[grp]=tpk+0 }
  if (mod ~ /Oleh/) grp_oleh[grp]=1
}
END{
  # reference per group + fire-class flag
  for (g in grp_n) {
    fire = (grp_hasfire[g] || grp_shotpool[g]) ? 1 : 0
    grp_fire[g]=fire
    ref="NA"
    if (g in grp_lfire) { n=split(grp_lfire[g],a," "); ref=med(a,n) }
    else if (g in grp_lall) {                  # fallback: loudest sustained file
      n=split(grp_lall[g],a," "); mx=a[1]; for(i=2;i<=n;i++) if(a[i]+0>mx+0) mx=a[i]; ref=mx
    }
    grp_ref[g]=ref
  }
  # baseline = median ref across Oleh fire-class WEAPON groups
  bn=0
  for (g in grp_n) if (grp_oleh[g] && grp_fire[g] && grp_cls[g]=="WEAPON" && grp_ref[g]!="NA") base_arr[++bn]=grp_ref[g]+0
  baseline = med(base_arr, bn)
  printf("baseline (median Oleh fire-class weapon ref): %s LUFS  (from %d groups)\n", baseline, bn) > "/dev/stderr"
  printf("tolerance: +/-%s LU   ceiling: %s dBTP\n", TOL, CEIL) > "/dev/stderr"

  print "group\tclass\tfire\tn\tref_lufs\tmaxpk\tgain\tgain_clamped\tstatus\tmod" > OUT
  outliers=0; moved=0
  # deterministic-ish order: just iterate; downstream sorts for review
  for (g in grp_n) {
    cls=grp_cls[g]; fire=grp_fire[g]; ref=grp_ref[g]; mpk=(g in grp_maxpk?grp_maxpk[g]:"NA")
    gain=0; status="untouched"
    if (!fire)            status="skip-mechanical"
    else if (ref=="NA")   status="no-ref"
    else if (baseline=="NA") status="no-baseline"
    else {
      d = baseline - (ref+0)
      if (d > TOL+0 || d < -(TOL+0)) { gain=d; status="OUTLIER"; outliers++ }
      else status="in-band"
    }
    gc=gain
    if (gain!=0 && mpk!="NA") {                 # clamp positive gain so peak<=ceiling
      if (mpk+gain > CEIL+0) gc = CEIL+0 - mpk
      if (gc<0 && gain>0) gc=gc; # turning-up clamped down; turning-down never clips
    }
    if (gc!=0) moved++
    printf("%s\t%s\t%s\t%d\t%s\t%s\t%.2f\t%.2f\t%s\t%s\n", g, cls, (fire?"Y":"N"), grp_n[g], ref, mpk, gain, gc, status, grp_mod[g]) >> OUT
  }
  printf("groups: %d   fire-class outliers: %d   groups moved: %d\n", length(grp_n), outliers, moved) > "/dev/stderr"
}
' "$IN"

echo "-> $OUT"
echo "review:  sort -t$'\\t' -k9,9 -k7,7g $OUT   # outliers + largest gains first"
exit 0
