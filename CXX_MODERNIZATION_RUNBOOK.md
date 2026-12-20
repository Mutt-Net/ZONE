# C++ Modernization Runbook — Execution Order & Commands

How to execute each phase of the modernization plan. Run these steps
sequentially. Each step produces a clean, compilable state before the
next begins.

**Prerequisites:**
- VS 2022 Build Tools with `clang-tidy` (available via `clang-tidy` component
  in VS Installer, or standalone from LLVM 17+)
- `engine/` submodule checked out at a clean working copy
- CMake presets configured (`MSVS.MSVC.Ninja.AVX2` is the active one)

---

## Phase A — Automated Tooling

### A0 — Setup

```powershell
# Ensure clang-tidy is available
clang-tidy --version

# Generate compile_commands.json (needed by clang-tidy)
cd B:\Z.O.N.E\engine
cmake --preset MSVS.MSVC.Ninja.AVX2 -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
# The _build directory now has compile_commands.json
```

### A1 — NULL → nullptr

```powershell
# Run clang-tidy with modernize-use-nullptr across the engine
# Apply fixes directly with -fix
cd B:\Z.O.N.E\engine\src
clang-tidy -p ../_build/MSVS.MSVC.Ninja.AVX2 `
    -checks="-*,modernize-use-nullptr" `
    -fix `
    $(Get-ChildItem -Recurse -File -Include "*.cpp","*.h","*.hpp" | Resolve-Path -Relative)
```

**Review:** Verify no `NULL` remains (target: 0 hits from grep).
```powershell
Get-ChildItem -Recurse -File -Include "*.cpp","*.h" -LiteralPath "B:\Z.O.N.E\engine\src" |
    Select-String -Pattern "\bNULL\b" | Measure-Object
```
Expected: 0 (all 4,058 converted).

### A2 — Add override

```powershell
clang-tidy -p ../_build/MSVS.MSVC.Ninja.AVX2 `
    -checks="-*,modernize-use-override" `
    -fix `
    $(Get-ChildItem -Recurse -File -Include "*.cpp","*.h","*.hpp" | Resolve-Path -Relative)
```

**Review:** Build the engine and check for compiler warnings about
missing `override`:
```powershell
cd B:\Z.O.N.E\engine
cmake --build _build/MSVS.MSVC.Ninja.AVX2 --config RelWithDebInfo `
    --target Anomaly.DX12.AVX2 2>&1 | Select-String -Pattern "override"
```

### A3 — Loop conversion

```powershell
clang-tidy -p ../_build/MSVS.MSVC.Ninja.AVX2 `
    -checks="-*,modernize-loop-convert" `
    -fix `
    $(Get-ChildItem -Recurse -File -Include "*.cpp" | Resolve-Path -Relative)
```

**Review:** Spot-check 10% of changed files — verify the index variable
wasn't used for anything other than element access.

### A4 — C-cast flagging (output to report, no auto-fix)

```powershell
clang-tidy -p ../_build/MSVS.MSVC.Ninja.AVX2 `
    -checks="-*,cppcoreguidelines-pro-type-cstyle-cast" `
    $(Get-ChildItem -Recurse -File -Include "*.cpp" | Resolve-Path -Relative) `
    2>&1 | Out-File -FilePath "CXX_CSTYLE_CASTS.txt"
```

**Review manually:** Parse the report. ~4,000 casts are straightforward
(`T*` → `static_cast<T*>`, numeric → `static_cast<T>()`). ~400 are
ambiguous (function-pointer disambiguation, Win32 `LPARAM`/`WPARAM`,
D3D `D3DXMATRIX*` ↔ `Fmatrix*` reinterpretation). Fix the unambiguous
batch in a second pass with targeted sed replacements, then review the
ambiguous ones by hand.

---

## Phase B — Per-File Manual Audit

### B1 — BOOL → bool

**Strategy:** Process subsystems bottom-up (no dependencies on changed API):

```
Day 1-2:  xrCore/         (foundation, no engine deps)
Day 3-5:  xrCDB/          (collision, depends on xrCore)
Day 6-8:  xrPhysics/      (physics, depends on xrCore)
Day 9-11: xrEngine/       (engine core, depends on xrCore)
Day 12-18: xrGame/        (largest, depends on everything above)
Day 19-20: Render backends (DX9/10/12/VK — each different style baseline)
```

**Per-file pattern:**
1. Read header. Mark every `BOOL` member and return type.
2. Is it a Win32 callback? (`WINAPI`, `WNDPROC`, `DllMain`, `DLGPROC`) → keep `BOOL`.
3. Is it a virtual override of an external interface? (`ISheduled::`, `pureRender::`, `IGame_Level::`) → needs interface decision first.
4. Everything else → change to `bool`.
5. Update `.cpp` bodies: `TRUE`→`true`, `FALSE`→`false`, `if (x == TRUE)`→`if (x)`.

**Special patterns to watch for:**
```cpp
// Before:
BOOL CRenderDevice::Begin() { ... return TRUE; }

// After:
bool CRenderDevice::Begin() { ... return true; }

// Before: double-bang idiom (becomes unnecessary)
return !!m_flags.test(flActive);

// After:
return m_flags.test(flActive);
```

### B2 — enum → enum class

**Decision rules applied per enum:**

| Enum Type | Action |
|-----------|--------|
| `enum { CONST1 = x, CONST2 = y }` (anonymous) | Keep as-is, or → `inline constexpr` |
| `enum Foo { A, B, C }` named, in function params | → `enum class Foo { A, B, C }` |
| `enum { flFlag1 = 1<<0 }` bitmask | Keep plain (bitwise ops) |
| Forward-declared in namespace | → `enum class` |
| Exposed to Lua | → `enum class` + `static_cast<int>()` at binding |

**Quick find:**
```powershell
# Find all plain enum declarations
Get-ChildItem -Recurse -File -Include "*.h" -LiteralPath "B:\Z.O.N.E\engine\src" |
    Select-String -Pattern "^enum\s+\w+\s*\{"
```

### B3 — const → constexpr

**Targets in priority order:**
1. `math_constants.h` — `const float` → `constexpr float` (PI, EPS, etc.)
2. Header-level game constants (damage values, timing, physics params)
3. `static const` class members → `static constexpr`
4. `#define` numeric macros → `constexpr` (not string macros)

### B4 — noexcept

```powershell
# Find all getter-like functions missing noexcept
Get-ChildItem -Recurse -File -Include "*.h" -LiteralPath "B:\Z.O.N.E\engine\src" |
    Select-String -Pattern "(bool|u32|float|int|const char\*|LPCSTR)\s+\w+\s*\(.*\)\s*(const\s*)?\s*;" |
    Where-Object { $_ -notmatch "noexcept" }
```

**Apply per function:** `bool Paused()` → `bool Paused() noexcept`
Destructors: add `noexcept` explicitly to all (`~Foo() noexcept`).

### B5 — volatile → atomic

**Files to change:**

| File | Variable | Fix |
|------|----------|-----|
| `xrEngine/device.h:392` | `volatile BOOL mt_bMustExit` | `std::atomic<bool> mt_bMustExit{false}` |
| `xrEngine/device.cpp:169` | `volatile u32 mt_Thread_marker` | `std::atomic<u32> mt_Thread_marker{0x12345678}` |
| `xrCore/xrSyncronize.h` | `xrCriticalSection` internal flags | Audit per use |

### B6 — C-cast review

Process `CXX_CSTYLE_CASTS.txt` per-subsystem. For each cast:

| Cast Pattern | Replace With | Count (est.) |
|-------------|--------------|-------------|
| `(T*)void_ptr` | `static_cast<T*>(void_ptr)` | ~1,200 |
| `(T*)unrelated_ptr` | `reinterpret_cast<T*>(unrelated_ptr)` | ~800 |
| `(int)float` | `static_cast<int>(float)` | ~1,000 |
| `(DWORD)value` | `static_cast<DWORD>(value)` | ~500 |
| `(void)expr` | `static_cast<void>(expr)` or just discard | ~400 |
| `(LPSTR)const_char_ptr` | `const_cast<LPSTR>(const_char_ptr)` | ~200 |
| Function ptr disambig | Keep C-style (best available syntax) | ~200 |

---

## Phase C — Architectural Decisions

### C0 — Land the variadic bug fix first (independent)

**File:** `xrCore/xrMemory_subst_msvc.h`
**Change:** Replace lines 74–176 (9 overloads) with one variadic template.
**Verification:** Build engine, run Rostok test. All code paths that used
the old overloads now route through the variadic. Zero behavioural delta.

### C1 — Benchmarks (run before starting C2/C3/C4)

Instrument three scenarios in the Rostok test scenario:

**C1a — string interning hit rate:**
```cpp
// Patch shared_str::operator== to log:
//   "INTERN_HIT" if lhs._get() == rhs._get()
//   "INTERN_MISS" otherwise (falls through to strcmp)
// Play 60 seconds at the Bar. Count hits vs misses.
```

**C1b — smart_cast vs dynamic_cast:**
```cpp
// In a combat-heavy scenario, time:
//   smart_cast<CBaseMonster*>(obj)  — 10,000 calls
//   dynamic_cast<CBaseMonster*>(obj) — 10,000 calls
// Compare mean + p99 latency.
```

**C1c — xr_new pool overhead:**
```powershell
# Run engine under ETW tracing:
# Measure xrMemory.mem_alloc() / xrMemory.mem_free() call count
# per frame during Rostok Bar scene.
```

### C2 — unique_ptr with custom deleter

Design decision dependent on C1c results. Implementation sketch:

```cpp
// engine/src/xrCore/zone_ptr.h (new file)
#pragma once
#include "xrMemory.h"

struct xr_delete_deleter {
    void operator()(void* p) noexcept {
        if (p) Memory.mem_free(p);
    }
};

// For POD / non-polymorphic types:
template <class T>
using xr_unique_ptr = std::unique_ptr<T, xr_delete_deleter>;

// Factory:
template <class T, class... Args>
xr_unique_ptr<T> xr_make_unique(Args&&... args) {
    return xr_unique_ptr<T>(xr_new<T>(std::forward<Args>(args)...));
}
```

### C3 — shared_str decision

Based on C1a results:
- **Intern hit rate ≥80%:** Keep `shared_str`. Add move constructor and
  `noexcept` to existing API. Don't migrate.
- **Intern hit rate <60%:** Phase out `shared_str` in favour of `std::string`.
  Start with the subsystems that construct strings most (LTX parsing, UI text).

### C4 — smart_cast decision

Based on C1b results:
- **Within 10% of dynamic_cast:** `#define smart_cast dynamic_cast`,
  remove the `FastDynamicCast-git` external dependency.
- **Significantly faster:** Keep `smart_cast`. Document the decision in
  `smart_cast.h`.

### C5 — pmr memory_resource

New file (no migration of existing code):

```cpp
// engine/src/xrCore/zone_memory_resource.h
#include <memory_resource>

class xr_memory_resource final : public std::pmr::memory_resource {
    void* do_allocate(size_t bytes, size_t alignment) override {
        return Memory.mem_alloc((u32)bytes);
    }
    void do_deallocate(void* p, size_t, size_t) override {
        Memory.mem_free(p);
    }
    bool do_is_equal(const memory_resource& other) const noexcept override {
        return this == &other;
    }
};
```

Usage in new code:
```cpp
static xr_memory_resource g_zone_resource;
std::pmr::vector<Fvector4> temp_positions{&g_zone_resource};
```

---

## Phase D — Tooling Gating

### D1 — Deploy .clang-tidy

Copy the `.clang-tidy` file (included with this doc set) to
`B:\Z.O.N.E\engine\.clang-tidy`.

```powershell
# Verify clang-tidy reads it:
clang-tidy -dump-config | Select-String -Pattern "modernize"
```

### D2 — CI gate

Add a check to the pre-deploy pipeline (after `script_linter` + `script_check`):

```powershell
# Reject if any new file introduces NULL
Get-ChildItem -Recurse -File -Include "*.cpp","*.h","*.hpp" `
    -LiteralPath "B:\Z.O.N.E\engine\src" |
    Select-String -Pattern "\bNULL\b"
if ($?) { Write-Error "NULL found — use nullptr instead"; exit 1 }
```

### D3 — Future: zone_cpp_tidy Rust tool

Analogous to `script_linter` for C++: a fast grep-based gate that catches
`NULL`, missing `override`, C-style casts. Rules in a config file checked
into the repo. Lower overhead than running clang-tidy on every commit.

---

## Verification Protocol

After each Phase step, verify with the existing test infrastructure:

```powershell
# 1. Build
cmake --build _build/MSVS.MSVC.Ninja.AVX2 --config RelWithDebInfo `
    --target Anomaly.DX12.AVX2

# 2. Deploy
Copy-Item _build/MSVS.MSVC.Ninja.AVX2/bin/RelWithDebInfo/AnomalyDX12AVX2.exe `
    "B:\STALKER-ZONE\bin\"

# 3. Run Rostok scenario (3 runs)
# Per TEST_SCENARIO.md — load test-rostok-hardsave → Bar → Arena, ~90s

# 4. Compare frametime band:
#   Phase-1 anchor: avg 35.0–37.8 · 1% low 13.9–15.1 · σ 12.0–13.4 ms
#   Post-refactor:  should match within margin
```

No regression on the Rostok frametime band is the acceptance gate.
