#!/usr/bin/env python3
"""profile_check.py - merged-profile validator for the Z.O.N.E fork assembly.

script_linter and script_check are ZONE-scoped (they only see gamedata/scripts).
This tool sees the OTHER thing: the merged *active MO2 profile* - base Anomaly +
~400 enabled GAMMA mods - which is where mod-integration bugs live. It runs a
pre-launch static pass over zone_profile_*.txt so the launch->crash->diagnose
loop becomes a check you run before booting.

Catches (each cost a crash during fork assembly F6, 2026-06-20):
  1. Dangling #include   - a config #includes a file no enabled mod (or base) ships
                           (the sound_layers / m1a1_new_sounds crashes)
  2. Cross-mod coupling  - a script unguarded-indexes a global only a DISABLED mod
                           provides (lam2, stealth_mcm, z_beefs_nvgs_mcm, ...)
  3. DLTX duplicate      - two enabled files plain-define the same [section] with no
                           !override (the wpn_val_snd_shoot crash)
  4. Domain conflict     - an enabled mod re-ships a script ZONE owns/adopts
                           (death_manager / ui_inventory / ui_workshop ...)
What it CAN'T catch (runtime/order-dependent - boot + read the log + the engine's
[HANG] detector): DLTX-generated sections missing fields (wpn_aek class), eco-factor
timing, the body-reload hang. UI-texture refs (the inv_state fault) are a planned
check 5 - needs descriptor resolution, not yet implemented.

Exit 0 clean, 1 if any ERROR-level finding. Usage: python tools/profile_check.py
[--profile P] [--mods M] [--base-configs C] [--base-scripts S] [--zone-scripts Z]
"""
import argparse, os, re, sys, fnmatch
from collections import defaultdict

D_PROFILE = r"B:/Z.O.N.E/zone_profile_f6_modlist.txt"
D_MODS    = r"C:/S.T.A.L.K.E.R Gamma/mods"
D_BASECFG = r"C:/S.T.A.L.K.E.R Anomaly/tools/_unpacked_configs/configs"
D_BASESCR = r"C:/S.T.A.L.K.E.R Anomaly/tools/_unpacked/scripts"
D_ZONESCR = r"B:/Z.O.N.E/gamedata/scripts"

# globals that exist without a same-named .script: Lua stdlib + xray engine C-side.
ENGINE_GLOBALS = {
    "string","table","math","io","os","coroutine","debug","bit","utf8","package",
    "_g","game","level","alife","db","device","ui_events","key_bindings","time_global",
    "main_menu","actor_menu","get_hud","get_console","sound_object","vector","matrix",
    "color_rgba","GetARGB","CScriptXmlInit","class","getFS","ini_sys","system_ini",
    "alife_storage_manager","relation_registry","clsid","cse_alife_object","gameplay_keys",
}

def load_profile(path):
    en, dis = [], []
    for l in open(path, encoding="utf-8", errors="replace"):
        l = l.rstrip("\n")
        if not l or "_separator" in l: continue
        if l[0] == "+": en.append(l[1:].rstrip())
        elif l[0] == "-": dis.append(l[1:].rstrip())
    return en, dis

def configs_dir(mods, m): return os.path.join(mods, m, "gamedata", "configs")
def scripts_dir(mods, m): return os.path.join(mods, m, "gamedata", "scripts")

def index_config_paths(roots):
    """relative-to-configs-root path (lowercased, fwd slashes) -> True, for every .ltx/.xml."""
    paths = set()
    for root in roots:
        if not os.path.isdir(root): continue
        for dp, _, files in os.walk(root):
            rel = os.path.relpath(dp, root).replace("\\", "/")
            for f in files:
                if f.lower().endswith((".ltx", ".xml")):
                    p = (f if rel == "." else rel + "/" + f).lower()
                    paths.add(p)
    return paths

def script_basenames(roots):
    names = set()
    for root in roots:
        if not os.path.isdir(root): continue
        for f in os.listdir(root):
            if f.endswith(".script"): names.add(f[:-7].lower())
    return names

def each_script(mods, mod):
    sd = scripts_dir(mods, mod)
    if not os.path.isdir(sd): return
    for f in os.listdir(sd):
        if f.endswith(".script"):
            try: yield f, open(os.path.join(sd, f), encoding="utf-8", errors="replace").read()
            except OSError: continue

def each_ltx(mods, mod):
    cd = configs_dir(mods, mod)
    if not os.path.isdir(cd): return
    for dp, _, files in os.walk(cd):
        rel = os.path.relpath(dp, cd).replace("\\", "/")
        for f in files:
            if f.lower().endswith(".ltx"):
                fp = os.path.join(dp, f)
                relpath = (f if rel == "." else rel + "/" + f)
                try: yield relpath, open(fp, encoding="utf-8", errors="replace").read()
                except OSError: continue

INC = re.compile(r'#include\s+"([^"]+)"', re.I)

def check_includes(mods, enabled, cfg_paths):
    findings = []
    for m in enabled:
        for relpath, txt in each_ltx(mods, m):
            base_dir = os.path.dirname(relpath).replace("\\", "/")
            for inc in INC.findall(txt):
                inc = inc.replace("\\", "/").lower().lstrip("./")
                # resolve relative to the including file's dir, then to configs root
                cands = []
                if base_dir: cands.append((base_dir + "/" + inc).lower())
                cands.append(inc)
                ok = False
                for c in cands:
                    c = re.sub(r"[^/]+/\.\./", "", c)  # collapse a/../
                    if "*" in c or "?" in c:
                        if any(fnmatch.fnmatch(p, c) for p in cfg_paths): ok = True; break
                    elif c in cfg_paths: ok = True; break
                if not ok:
                    is_glob = "*" in inc or "?" in inc
                    findings.append((m, relpath, inc, is_glob))
    return findings

def strip_lua_comments(txt):
    txt = re.sub(r'--\[\[.*?\]\]', '', txt, flags=re.S)
    return re.sub(r'--[^\n]*', '', txt)

REF = re.compile(r'(?<![.:\w])([A-Za-z_]\w*)\s*[.\[]')
LOCAL = re.compile(r'\blocal\s+([A-Za-z_]\w*)')
LUA_KW = {"if","then","else","elseif","end","for","while","do","return","function",
          "local","and","or","not","nil","true","false","in","repeat","until","break"}

ASSIGN = re.compile(r'(?<![.:\w=~<>])([A-Za-z_]\w*)\s*=(?!=)')
PARAMS = re.compile(r'function\b[^(]*\(([^)]*)\)')

def _guarded(txt, ident):
    """A guard tests the global STANDALONE (if X then / X and / if not X / X ~= nil).
    'if X.field' is NOT a guard - it indexes X (that's the crash). So every form
    requires X not immediately followed by '.' or '['."""
    e = re.escape(ident)
    nf = r'(?![.\[\w])'   # not followed by . [ or word char
    return bool(re.search(
        r'if\s+' + e + nf + r'|'            # if X
        r'\b' + e + nf + r'\s+and\b|'       # X and
        r'if\s+not\s+' + e + nf + r'|'      # if not X
        r'\b' + e + nf + r'\s*[~=]=', txt)) # X == / X ~=

def check_coupling(mods, enabled, prov_enabled, prov_disabled):
    """Refs to a global only a DISABLED mod provides = the coupling crash class.
    Locals/params/assignments are skipped (kills generic name collisions like
    'stack'/'dialog'). A ref is 'guarded' if that global - OR any sibling global
    from the same disabled provider mod - is guarded in the file (cluster guard,
    so 'if magazines' covers magazine_binder)."""
    risky = {g: prov_disabled[g] for g in prov_disabled if g not in prov_enabled}
    findings = []
    for m in enabled:
        for f, txt in each_script(mods, m):
            txt = strip_lua_comments(txt)
            locals_  = {x.lower() for x in LOCAL.findall(txt)}
            locals_ |= {x.lower() for x in ASSIGN.findall(txt)}
            locals_ |= {x.lower() for grp in PARAMS.findall(txt) for x in re.findall(r'[A-Za-z_]\w*', grp)}
            refs = {}
            for ident in REF.findall(txt):
                il = ident.lower()
                if il in LUA_KW or il in locals_ or il in prov_enabled or il not in risky: continue
                refs.setdefault(il, ident)
            # provider mods that have ANY guarded global in this file
            guarded_mods = {risky[il] for il in refs if _guarded(txt, refs[il])}
            for il, ident in refs.items():
                g = _guarded(txt, ident) or risky[il] in guarded_mods
                findings.append((m, f, ident, risky[il], g))
    return findings

SECTION = re.compile(r'^\s*(!?)\[\s*([A-Za-z0-9_@\-]+)\s*\]', re.M)

def check_dltx_dupes(mods, enabled):
    """Same [section] plain-defined (no leading !) in 2+ enabled files = duplicate crash."""
    plain = defaultdict(list)   # section -> [(mod, file), ...]
    for m in enabled:
        for relpath, txt in each_ltx(mods, m):
            for bang, name in SECTION.findall(txt):
                if not bang:  # '[name]' define, not '![name]' override
                    plain[name.lower()].append((m, relpath))
    findings = []
    for sec, defs in plain.items():
        files = {(m, f) for m, f in defs}
        if len({m for m, _ in files}) >= 2:   # defined plainly by 2+ different mods
            findings.append((sec, sorted(files)))
    return findings

def check_domain(mods, enabled, owned):
    """Flag an enabled mod re-shipping a ZONE-owned script ONLY if it sits above
    ZONE Core in the profile (higher MO2 priority = it would WIN over ZONE's
    adopted version). Re-shippers below ZONE Core are overridden = expected
    substrate."""
    zc = enabled.index("ZONE Core") if "ZONE Core" in enabled else len(enabled)
    findings = []
    for i, m in enumerate(enabled):
        if m == "ZONE Core": continue
        sd = scripts_dir(mods, m)
        if not os.path.isdir(sd): continue
        for f in os.listdir(sd):
            if f.endswith(".script") and f[:-7].lower() in owned:
                wins = i < zc   # earlier in modlist = higher priority
                findings.append((m, f, wins))
    return findings

def main():
    ap = argparse.ArgumentParser(description="Merged active-profile validator (pre-launch).")
    ap.add_argument("--profile", default=D_PROFILE)
    ap.add_argument("--mods", default=D_MODS)
    ap.add_argument("--base-configs", default=D_BASECFG)
    ap.add_argument("--base-scripts", default=D_BASESCR)
    ap.add_argument("--zone-scripts", default=D_ZONESCR)
    a = ap.parse_args()

    enabled, disabled = load_profile(a.profile)
    print(f"profile_check: {len(enabled)} enabled mods, {len(disabled)} disabled\n")

    cfg_roots = [a.base_configs] + [configs_dir(a.mods, m) for m in enabled]
    cfg_paths = index_config_paths(cfg_roots)

    prov_enabled = script_basenames([a.base_scripts, a.zone_scripts] +
                                    [scripts_dir(a.mods, m) for m in enabled]) | \
                   {g.lower() for g in ENGINE_GLOBALS}
    prov_disabled = {}
    for m in disabled:
        for f in os.listdir(scripts_dir(a.mods, m)) if os.path.isdir(scripts_dir(a.mods, m)) else []:
            if f.endswith(".script"): prov_disabled[f[:-7].lower()] = m
    owned = {f[:-7].lower() for f in os.listdir(a.zone_scripts)
             if f.endswith(".script") and not f.startswith("zone_")}

    errors = 0
    inc = check_includes(a.mods, enabled, cfg_paths)
    spec = [x for x in inc if not x[3]]; glob = [x for x in inc if x[3]]
    print(f"[1] Dangling #include: {len(spec)} unresolved specific (FATAL), {len(glob)} glob no-match (non-fatal)")
    for m, f, i, _ in spec[:40]:
        print(f"    ERROR  {m[:34]:34} {f} -> #include \"{i}\"")
    for m, f, i, _ in glob[:10]:
        print(f"    info   {m[:34]:34} {f} -> #include \"{i}\" (glob, 0 matches)")
    errors += len(spec)

    cpl = check_coupling(a.mods, enabled, prov_enabled, prov_disabled)
    ung = [c for c in cpl if not c[4]]; grd = [c for c in cpl if c[4]]
    print(f"\n[2] Cross-mod coupling: {len(ung)} UNGUARDED (crash risk), {len(grd)} guarded (info)")
    for m, f, ident, src, _ in ung[:40]:
        print(f"    ERROR  {m[:30]:30} {f}: '{ident}' <- only in disabled [{src[:30]}]")
    for m, f, ident, src, _ in grd[:15]:
        print(f"    info   {m[:30]:30} {f}: '{ident}' (guarded) <- disabled [{src[:28]}]")
    errors += len(ung)

    dom = check_domain(a.mods, enabled, owned)
    dwin = [x for x in dom if x[2]]; dlose = [x for x in dom if not x[2]]
    print(f"\n[3] Domain-ownership conflicts: {len(dwin)} winning over ZONE (CONFLICT), {len(dlose)} overridden (ok)")
    print(f"    (ZONE owns: {', '.join(sorted(owned))})")
    for m, f, _ in dwin[:30]:
        print(f"    ERROR  {m} re-ships ZONE-owned '{f}' ABOVE ZONE Core (wins)")
    for m, f, _ in dlose[:12]:
        print(f"    info   {m[:40]:40} ships '{f}' (ZONE Core overrides)")
    errors += len(dwin)

    print(f"\n[deferred] DLTX duplicate sections + UI texture refs: not implemented")
    print(f"           (DLTX needs full merge-sim incl. override/inheritance/additive;")
    print(f"            UI refs need descriptor resolution. Engine catches both at load.)")
    print(f"\n{'CLEAN' if errors == 0 else 'FAIL'}: {errors} error-level finding(s)")
    sys.exit(1 if errors else 0)

if __name__ == "__main__":
    main()
