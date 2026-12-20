# C++ Modernization Hotspots — Per-File Density Map

Files with the highest density of C++03-era patterns. Priority for Phase B
manual audit. Sorted by estimated engineer-hours to fix.

---

## Tier 1 — Critical (correctness bugs + highest impact)

| File | Lines | Issues | Est. Time |
|------|-------|--------|-----------|
| `xrEngine/device.h` | ~400 | `volatile BOOL mt_bMustExit` (data race), `BOOL`×15, `NULL`×5, `0`-as-null, no `override`, no `noexcept`, raw owning pointers | 2-3 h |
| `xrEngine/device.cpp` | 867 | 83 catalogued issues: 22 BOOL, 15 NULL, 8 C-casts, 6 lock-safety (no RAII), 2 volatile threading, `string256` stack buf | 4-6 h |
| `xrCore/xrMemory_subst_msvc.h` | 206 | Copy-paste bug (P8/P9, line 155), 10-overload variadic hack, C-casts×10, NULL×4, `const_cast` hack | 1 h |
| `xrCore/xrstring.h` | 266 | `char value[1]` struct hack (UB), manual ref-count, no thread-safety, `0`-as-null×5 | 2-3 h |
| `xrGame/ai/stalker/ai_stalker.cpp` | 1,780 | 22 raw owning pointers, 6 `xr_delete` in dtor, 6 more NOT deleted (leak suspects), `NULL`/`0` interleaved, no `override` | 4-6 h |

---

## Tier 2 — High (architectural core)

| File | Lines | Issues | Est. Time |
|------|-------|--------|-----------|
| `xrCore/_stl_extensions.h` | 442 | `xr_vector` wrapper, `xalloc<T>` allocator with C-casts, `u32 size()` narrowing, `namespace std` pollution (UB), `#include <hash_map>` (pre-standard) | 2-3 h |
| `xrCore/_types.h` | 69 | `typedef char string256[256]`, `u32`/`u16` aliases (redundant with `<cstdint>`), `BOOL` redefinition | 30 min |
| `xrCore/Xr_ini.cpp` | ~1,200 | `NULL`×30+, C-casts×15, iterator loops×20, `string_path` stack buffers×15, plain `enum InsertType`, `char[256]` section lookups | 3-5 h |
| `xrPhysics/PHElement.h` | 315 | Anonymous bitmask `enum{}`, `IC` per method, `BOOL`/`bool` mixed, no `override`, no `constexpr`, `NULL`×10 | 2-3 h |
| `xrPhysics/PHShell.cpp` | 1,848 | C-cast density 1 per 200 lines, all iterator loops, `xr_new`/`xr_delete`×43, no RAII lock | 4-6 h |
| `xrCDB/xrCDB.h` | 251 | `#pragma pack`, `enum { ... }` constants, `BOOL`×74, no `override`, `IC`/`ICF` macros, `non_copyable` reimplementation | 2 h |
| `xrEngine/xr_ioc_cmd.h` | ~500 | `typedef char TInfo[512]`, `string256` buffers, `xr_strcat`/`xr_sprintf`, pointer-walk loop, `NULL`×3, ONE `nullptr` bright spot | 2-3 h |

---

## Tier 3 — Render Backend Density Comparison

| Backend | Files | Era | `auto` | `nullptr` | Range-for | C-casts | `xr_new` | `IC`/`ICF` | Est. Time |
|---------|-------|-----|--------|-----------|-----------|---------|----------|------------|-----------|
| DX9 | ~30 | C++03 | 0 | 0 | 0 | Yes | Yes | Pervasive | 1-2 days |
| DX10 | ~50 | C++03 | Rare | 0 | 0 | Yes | Yes | Pervasive | 2-3 days |
| DX12 | ~30 | C++11/14 | Frequent | Consistent | Yes | No | **No** | No | 4-6 h |
| VK | ~60 | C++14/17 | Pervasive | Universal | Yes | No | **Yes** | No | 6-8 h |

**Note:** VK backend retains `xr_new`/`xr_delete` (lines 302, 307, 505,
513, 975 in vkHW.cpp) while DX12 dropped them. VK also has the most
modern C++ overall but lives alongside the legacy allocator.

---

## Tier 4 — Game AI / Gameplay (largest code mass)

| Directory | Files | Est. Lines | Issues | Est. Time |
|-----------|-------|------------|--------|-----------|
| `xrGame/ai/` | ~250 | ~80,000 | Raw ptrs everywhere, no override, no enum class, BOOL mixed with bool, all loops index/iterator, zero constexpr, zero range-for (except 2 files) | 2-3 weeks |
| `xrGame/ui/` | ~200 | ~60,000 | UI classes use `bool` for members but `BOOL` for engine overrides, `string256`/`string_path` buffers, old-style event handling | 1-2 weeks |
| `xrGame/ *.cpp` | ~150 | ~50,000 | Script registrations, C-casts for overload disambig, `#pragma optimize("s",on)` | 1 week |

---

## Tier 5 — Infrastructure (small, quick wins)

| File | Lines | Issues | Time |
|------|-------|--------|------|
| `xrCore/FTimer.h` | 235 | `const float&` pass-by-ref, `u64→u32` truncation, `BOOL g_bEnableStatGather`, `typedef CTimerBase inherited;` | 30 min |
| `xrCore/math_constants.h` | ~50 | `const float` → `constexpr float` | 10 min |
| `xrCore/_flags.h` | 107 | `BOOL value`, `BOOL` return types, leading-underscore names (`_or`, `_and`), `IC` macros | 20 min |
| `xrCore/intrusive_ptr.h` | 130 | Safe-bool idiom → `explicit operator bool()`, `enum { result }` → `static_assert`, `STATIC_CHECK` macro | 20 min |
| `xrCore/math_funcs_inline.h` | 187 | `ICF` macros, `BOOL` returns, `_abs` → `std::abs`, `clamp` → `std::clamp` (C++17) | 30 min |

---

## Summary

| Tier | Files | Est. Hours | Priority |
|------|-------|-----------|----------|
| 1 — Correctness bugs | 5 | 12-18 h | **HIGH — active data races** |
| 2 — Architectural core | 6 | 14-18 h | HIGH |
| 3 — Render backends | ~170 | 16-24 h | MEDIUM |
| 4 — Game AI/Gameplay | ~600 | 80-160 h | LOW (largest, highest-touch) |
| 5 — Infrastructure | 7 | 2-3 h | QUICK WINS |

**Total estimate:** 124-223 hours across ~800 high-value files.
Remaining 3,400 files (~350 headers) are affected by type-level changes
(`u32`→`uint32_t`) that touch everything but change nothing visible.
