# Z.O.N.E C++ Modernization Plan

**Status:** 2026-07-15 — exhaustive sweep compiled, awaiting green light.
**Scope:** All 4,249 C++ files across 13 engine subsystems + 6 render backends.
**Target:** C++17 (`CMAKE_CXX_STANDARD 17` already set in `XRay.Compiler.cmake:4`).

---

## 0. Executive Summary

The xray-monolith engine is a C++03 codebase compiled as C++17. The compiler
allows `if constexpr`, `std::optional`, range-for, lambdas, `enum class` and
every C++11/14/17 feature — but 90%+ of the code never uses them.

**Three code generations coexist in the same tree:**

```
xrCore, xrGame, xrPhysics, xrCDB, xrRenderDX9/10
  └─ C++03 (2004–2010) — IC/ICF macros, C-casts,
     NULL, xr_new/xr_delete, index loops, no override

xrRenderDX12, xrEngine (partial)
  └─ C++11/14 (2024–2025) — auto, range-for, nullptr,
     braced init, dropped xr_new

xrRenderVK/R5VK, FSR2 integration
  └─ C++14/17 (2025–2026) — lambdas, constexpr,
     std::size(), member-initialiser structs
```

**The goal:** converge the entire tree on the VK backend's style — modern C++
idioms without fighting the engine's existing infrastructure.

**Four-part execution:** automated tooling (Phase A) → per-file manual audit
(Phase B) → architectural decisions (Phase C) → tooling gating (Phase D).

---

## 0.1 Sequencing vs. `ZONE_ENGINE_ROADMAP`

This plan doesn't run as a flat A→B→C→D sweep across all 4,249 files. It's
justified on two separate axes, and they don't apply evenly across the tree:

- **Resource-reclaim value** — `ZONE_ENGINE_ROADMAP.md`'s own gate for
  pre-network engine work: "does it reclaim a CPU/GPU/bandwidth/VRAM resource
  networking needs." Almost nothing in this plan clears that bar on its own —
  the exception is B5 (`volatile`→`atomic`), which is an active data race
  relevant to E3's determinism goal, and C1 (the `xr_new` bug fix).
- **Iteration-speed / stability value** — standardizing the subsystems E1/E2
  keep touching makes that ongoing work easier and more stable, independent of
  any CPU/GPU payoff. This is the real justification for most of the rest of
  the plan, but it only applies to subsystems still under active development —
  not to code the roadmap doesn't currently plan to touch.

Reprioritized into three bands:

| Band | Scope | Rationale |
|------|-------|-----------|
| **Now** (parallel with E1.1) | C1 (`xr_new` bug), B5 (`volatile`→`atomic`) | Cheap, correctness-relevant to E3 determinism |
| **Near-term** | Phase A + B1-B4, scoped to `xrCore/`, `xrEngine/`, `xrCDB/`, `xrPhysics/`, and the render backends (`xrRenderVK`, `xrRenderDX12`, `xrRenderPC_R4`) | These are the subsystems E1 (motion vectors, GPU-driven rendering, occlusion culling, temporal upscaling) and E2 (TAA, PBR, clustered lighting) will keep iterating in through this program |
| **Deferred** | Tier 4 (`xrGame/ai`, `xrGame/ui`, `xrGame/*.cpp`) + Phase C architectural decisions (C2-C5, all benchmark-gated) | Not on the E1/E2/E3 critical path; revisit once E1/E2 land and it's clear whether Phase N (networking) touches gameplay code enough to justify it |

---

## 1. Full-Eye Grep Counts

| Pattern | Count | Modern Equivalent | Gap |
|---------|-------|-------------------|-----|
| `xr_new<` | 2,606 | `std::make_unique<T>` + custom deleter | Architectural |
| `xr_delete(` | 1,098 | – (paired with above) | Architectural |
| `NULL` | 4,058 | `nullptr` | Phase A |
| `nullptr` | 690 | (already correct) | Growing, outnumbered 6:1 |
| `smart_cast<` | 3,305 | `dynamic_cast<T*>` | Architectural |
| `BOOL` | 14,810 | `bool` (internal use) | Phase B |
| `override` | 752 | (already correct) | Phase A |
| `constexpr` | 35 | — | Phase B |
| `enum class` | 0 | — | Phase B |
| C-style casts | ~4,400 | `static_cast`/`reinterpret_cast`/`const_cast` | Phase A |
| Index-for loops | 2,454 | range-for | Phase A |
| Range-for loops | 114 | (already correct) | Rare (38 files) |
| `noexcept` | 9 | — | Phase B |
| `std::move` | 19 | — | Phase B |
| `std::optional` | 4 | — | Phase B |
| `volatile` (threading) | ~20 | `std::atomic<T>` | Phase B |
| `IC`/`ICF` macros | Thousands | `inline` / `constexpr` | Phase C |
| `#pragma pack(push,8)` | Many | `alignas()` / structured | Phase C |

---

## 2. Phase Breakdown

### Phase A — Automated (clang-tidy)

Zero behavioural change. Machine-safe.

| Step | Tool | Sites | Risk | Time |
|------|------|-------|------|------|
| A1 `NULL`→`nullptr` | `modernize-use-nullptr` | 4,058 | None | 10 min run |
| A2 Add `override` | `modernize-use-override` | ~2,000 missing | None | 10 min run |
| A3 Range-for convert | `modernize-loop-convert` | ~1,500 of 2,454 | Low | 10 min run + spot-check |
| A4 Flag C-casts | `cppcoreguidelines-pro-type-cstyle-cast` | ~4,400 | Flags only | 10 min run |

**A3 caveat:** ~954 index loops cannot be auto-converted (index arithmetic,
reverse iteration, container mutation mid-loop). These are flagged for
human review in Phase B.

**A4 output:** clang-tidy generates a `-fix-errors` diff that turns each
C-cast into the appropriate named C++ cast where unambiguous, and emits
warnings where it cannot decide. Human reviews the warnings.

### Phase B — Per-File Manual Audit

One engineer pass per file. Mechanical within each file, but needs human
judgement for boundary cases.

| Step | What | Sites | Risk | Estimated |
|------|------|-------|------|-----------|
| B1 `BOOL`→`bool` | Internal API only | ~12,000 (of 14,810) | Low-Med | 2-3 weeks |
| B2 `enum`→`enum class` | ~700 enums | Medium | 1-2 weeks |
| B3 `const`→`constexpr` | Headers + game constants | ~500 candidates | Low | 3-5 days |
| B4 `noexcept` | Getters, dtors, moves | ~1,500 candidates | Low | 2-3 days |
| B5 `volatile`→`atomic` | Threading correctness | ~20 variables | Medium | 1 day |
| B6 C-cast review | Fix A4 warnings | ~400 ambiguous | Low | 3-5 days |

**B1 — BOOL→bool strategy:**
- `WINAPI`-annotated callbacks → keep `BOOL` (ABI with Windows)
- `IRenderDeviceRender` interface → keep `BOOL` (virtual dispatch,
  third-party implementors may exist)
- Everything else (game logic, engine internals, math, physics) → `bool`

**B2 — enum→enum class rules:**
- Anonymous enums used as constant containers (e.g. `enum { MAX_ZONES = 24 }`)
  → `inline constexpr` or leave (well-understood idiom)
- Named enums in function signatures → `enum class` + update call sites
- Bitmask anonymous enums (e.g. `enum { flActive = 1 << 0 }`) → keep plain
  (bitwise ops on `enum class` require verbose casts)
- Lua-bound enums (in `*_script.cpp`) → convert to `enum class`, add
  `static_cast<int>()` at each binding site
- Enums used as array indices → `enum class` with explicit `to_underlying`

### Phase C — Architectural Decisions

These change memory model, RTTI strategy, or allocator design. Each needs
a decision + benchmark before implementation.

| Step | What | Sites | Risk | Requires |
|------|------|-------|------|----------|
| C1 | Variadic `xr_new` bug fix | 1 header | None | — |
| C2 | `unique_ptr` + custom deleter | 3,704 | High | Benchmark |
| C3 | `shared_str` assessment | 1,000+ files | High | Benchmark |
| C4 | `smart_cast` benchmark | 3,305 | Medium | Benchmark |
| C5 | `pmr` memory_resource | New code | Low | Decision |

**C1 — Fix the copy-paste bug in `xrMemory_subst_msvc.h:155`:**
```cpp
// CURRENT (line 155 — P8 used TWICE, P9 never defined):
template <class T, class P1, ..., class P9>
IC T* xr_new(const P1& p1, ..., const P8& p8, const P8& p9);

// FIX — single variadic template:
template <class T, class... Args>
IC T* xr_new(Args&&... args) {
    T* ptr = static_cast<T*>(Memory.mem_alloc(sizeof(T)));
    return ::new (ptr) T(std::forward<Args>(args)...);
}
```
This alone eliminates 8 of the 10 overloads and the latent P8/P9 bug.

**C2 — unique_ptr feasibility:**
`xrMemory` pools provide frame-level allocation tracking and leak detection.
`std::unique_ptr<T, Deleter>` can route `Deleter::operator()` through
`Memory.mem_free()`. The design constraint is that `xr_new` must still
allocate from the pool — `unique_ptr` wraps the result, not replaces it.

```cpp
struct zone_delete {
    void operator()(void* p) noexcept { Memory.mem_free(p); }
};

template <class T, class... Args>
auto zone_make(Args&&... args) {
    return std::unique_ptr<T, zone_delete>(
        xr_new<T>(std::forward<Args>(args)...)
    );
}
```

**C3 — shared_str vs std::string:**
`shared_str` provides:
- String interning (global dedup via CRC hash)
- O(1) pointer-equality `operator==`
- Single-allocation header+data via `char value[1]` struct hack

`std::string` provides:
- SSO (no allocation for strings ≤15 chars on MSVC)
- Move semantics (O(1) pointer swap vs `shared_str`'s atomic refcount)
- Ecosystem compatibility (fmt, regex, `<algorithm>`)

**Benchmark needed:** produce a trace of `shared_str::operator==` calls
during a 60-second Rostok playthrough. What fraction are dedup hits
(compare pointer to same interned string) vs misses? If >80% hits,
interning is earning its keep. If <60%, SSO wins.

**C4 — smart_cast vs dynamic_cast:**
`fast_dynamic_cast.h` (external MIT library, v1.6 of 2016) precomputes
static offset tables for every class pair in the hierarchy. It is
single-header, vendored at `Externals/FastDynamicCast-git/`.

**Benchmark needed:** time 10,000 `smart_cast<CBaseMonster*>(obj)` vs
`dynamic_cast<CBaseMonster*>(obj)` in a monster-heavy combat scenario.
If within 10%, drop the external dependency. If significantly faster,
keep it.

**C5 — std::pmr integration:**
C++17's `std::pmr::memory_resource` provides a standard interface for
custom allocators. An `xr_memory_resource` adapter wrapping
`Memory.mem_alloc()`/`Memory.mem_free()` would let new code use
`std::pmr::vector<T>` instead of `xr_vector<T>`, dropping the custom
wrapper and its `u32 size()` narrowing.

Not a migration of existing `xr_vector` — those are too deeply embedded.
An opt-in for new subsystems (Vulkan render passes, FSR2 integration,
ZONE-specific engine additions).

### Phase D — Tooling Gating

| Step | What | Status |
|------|------|--------|
| D1 | Add `.clang-tidy` to engine root | Included in this doc set |
| D2 | CI gate: reject commits with new `NULL` or missed `override` | Pending |
| D3 | Add `script_linter`-style C++ tidy check to ZONE toolchain | Future |
| D4 | IWYU include-cleanup pass | Follow-up |

---

## 3. Risk Register

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|------------|
| BOOL→bool breaks Win32 callback ABI | Medium | Crash at startup | Keep `BOOL` on all `WINAPI` functions; audit per callback site |
| enum→enum class breaks Lua bindings | Medium | Method call fails | Only change enums NOT exposed to Lua; add `to_underlying` at binding site |
| volatile→atomic regresses spin-loop perf | Low | CPU usage changes | `std::atomic` with `memory_order_relaxed` matches `volatile` semantics exactly |
| Loop-convert changes iteration order | Low | Wrong results | clang-tidy only converts when index is unused outside element access |
| C-cast cleanup hits hot path perf | Low | Micro-regression | Use `reinterpret_cast` for the round-trip through void* (generates same asm) |
| xr_new variadic changes alignment | Negligible | — | Placement new on `Memory.mem_alloc` addr — same as today |
| unique_ptr custom deleter ABI | Low | Binaries differ | Header-only; same vtable layout |

---

## 4. Dependencies

```
Phase A standalone
  └─ clang-tidy (available in VS 2022 Build Tools)

Phase B depends on Phase A (clean baseline first)
  └─ B1, B2, B3, B4, B6 are parallelisable per-subsystem
  └─ B5 (volatile→atomic) priority: HIGH — active correctness bug

Phase C depends on design decisions + benchmarks
  └─ C1 (variadic bug fix) independent, can land today
  └─ C2, C3, C4 need benchmarking before start
  └─ C5 independent, not blocking

Phase D depends on Phase A (baseline established)
```

---

## 5. Resource Estimate

| Phase | Calendar Time | Engineer Hours | Band | Notes |
|-------|---------------|----------------|------|-------|
| A1–A4 | 2-3 days | 8-12 | Near-term | Scoped to xrCore/xrEngine/xrCDB/xrPhysics/render backends only; machine time + 10% spot-check |
| B1 BOOL→bool | 2-3 weeks | 80-120 | Near-term (in-scope subsystems) / Deferred (xrGame) | 12,000 sites total; most sit in `xrGame` — deferred |
| B2 enum→enum class | 1-2 weeks | 40-80 | Near-term (in-scope subsystems) / Deferred (xrGame) | Grouped by header |
| B3 const→constexpr | 3-5 days | 16-24 | Near-term | Mostly headers |
| B4 noexcept | 2-3 days | 8-16 | Near-term | Mechanical |
| B5 volatile→atomic | 1 day | 4-8 | **Now** | 20 variables — active data race |
| C1 variadic bug | 1 hour | 1 | **Now** | 1 header |
| C2–C4 benchmarks | 1 week | 8-16 | Deferred | Instrument + run + decide |
| C5 pmr adapter | 4-8 weeks | 40-80 | Deferred | New code only |
| **Total** | **8-16 weeks** | **200-360** | — | Of this, ~9 hours land Now; the rest splits between Near-term (in-scope subsystems only — a fraction of the B1/B2 figures above) and Deferred (Tier 4 `xrGame/ai`+`xrGame/ui`, ~124-160h, plus C2-C5) |

---

## 6. Concrete Bug Found During Sweep

**`xrMemory_subst_msvc.h:155` — latent copy-paste error in 10-arg `xr_new`:**
```cpp
// Bug: P8 parameter used twice, P9 variable never used
template <class T, class P1, class P2, class P3, class P4,
          class P5, class P6, class P7, class P8, class P9>
IC T* xr_new(const P1& p1, const P2& p2, const P3& p3, const P4& p4,
             const P5& p5, const P6& p6, const P7& p7,
             const P8& p8, const P8& p9)  // ← P8 twice!
{
    T* ptr = (T*)Memory.mem_alloc(sizeof(T));
    return new(ptr)T(p1, p2, p3, p4, p5, p6, p7, p8, p9);  // ← p9 never used
}
```
This template is never instantiated (no engine class has a 10-arg
constructor), but it's structurally broken. The variadic fix in C1
eliminates it entirely.

**`device.cpp` — threading correctness bug:**
```cpp
volatile BOOL mt_bMustExit;  // line 392 of device.h — no atomicity
// Set from one thread:
mt_bMustExit = TRUE;         // line 594
// Read from another:
while (mt_bMustExit)         // line 596 — data race
    Sleep(0);
```
`volatile` does not provide atomicity or memory ordering in C++11+.
This is a data race under the C++ memory model. Fix: `std::atomic<bool>`.
