# C++ Pattern Catalog — C++03 vs Modern

Concrete examples of every inconsistency found in the 4,249-file sweep.
Organised by category with line-numbered source excerpts, the modern
replacement, and the change classification (mechanical / needs review /
architectural).

---

## 1. Memory Management — `xr_new`/`xr_delete`

**Source:** `xrMemory_subst_msvc.h:76–199`
**Scale:** 2,606 `xr_new<` + 1,098 `xr_delete(` = 3,704 call sites

### Current pattern — 10 overloads for 0–9 constructor args:
```cpp
// Lines 78–81: 0-arg
template <class T>
IC T* xr_new() {
    T* ptr = (T*)Memory.mem_alloc(sizeof(T));   // C-style cast
    return new(ptr)T();
}

// Lines 84–89: 1-arg
template <class T, class P1>
IC T* xr_new(const P1& p1) {
    T* ptr = (T*)Memory.mem_alloc(sizeof(T));
    return new(ptr)T(p1);
}

// ... up to 10-arg at line 148–155. Bug: P8 used twice, P9 never defined.
template <class T, class P1, class P2, class P3, ...>
IC T* xr_new(const P1& p1, const P2& p2, ..., const P8& p8, const P8& p9)
```

### Modern replacement — variadic template:
```cpp
template <class T, class... Args>
IC T* xr_new(Args&&... args) {
    T* ptr = static_cast<T*>(Memory.mem_alloc(sizeof(T)));
    return ::new (ptr) T(std::forward<Args>(args)...);
}
```

### Manual deletion pattern:
```cpp
// xrMemory_subst_msvc.h:181–199 — two overloads (mutable + const T*&)
template <class T>
IC void xr_delete(T*& ptr) {
    if (ptr) {
        xr_special_free<is_polymorphic<T>::result, T>()(ptr);
        ptr = NULL;    // → nullptr
    }
}

// ai_stalker.cpp:112–117 — destructor does manual xr_delete for each member
CAI_Stalker::~CAI_Stalker() {
    xr_delete(m_pPhysics_support);
    xr_delete(m_animation_manager);
    xr_delete(m_brain);
    xr_delete(m_sight_manager);
    xr_delete(m_weapon_shot_effector);
    xr_delete(m_sound_user_data_visitor);
}
```

**Classification:** Architectural — `xrMemory` pool allocator must be
preserved. `unique_ptr` with custom deleter is the target.

---

## 2. Null Pointers — `NULL` / `0` vs `nullptr`

**Scale:** 4,058 `NULL` vs 690 `nullptr` (6:1 ratio)

### `NULL` in engine core:
```cpp
// xrCore/Xr_ini.cpp:16
XRCORE_API CInifile const* pSettings = NULL;

// xrCDB/ISpatial.cpp:10–11
ISpatial_DB* g_SpatialSpace = NULL;

// xrEngine/device.h:237
m_hWnd = NULL;
```

### `0` as null pointer:
```cpp
// device.cpp:45
ref_light precache_light = 0;

// ai_stalker.cpp:88—89 (interleaved with NULL on adjacent lines)
m_sound_user_data_visitor = 0;
m_movement_manager = 0;

// stalker_animation_manager.h:111–113
m_rotation = 0;
m_object = 0;
m_blend = 0;
```

### `nullptr` already in use (bright spot — GAMMA-era):
```cpp
// ai_stalker.h:871
m_holder = nullptr;    // inside #ifdef HOLDERCUSTOM_NEW

// dx12HW.cpp:51
m_pAdapter(nullptr);
```

**Classification:** Mechanical — search-and-replace across all 4,249 files.
`clang-tidy modernize-use-nullptr` with `-fix`.

---

## 3. C-Style Casts

**Scale:** ~4,400 C-style casts vs ~850 named C++ casts

### Cast from `void*`:
```cpp
// xrMemory_subst_msvc.h:79
T* ptr = (T*)Memory.mem_alloc(sizeof(T));
// → static_cast<T*>(Memory.mem_alloc(sizeof(T)))
```

### Win32/D3D interop:
```cpp
// device.cpp:406
D3DXMatrixInverse((D3DXMATRIX*)&mInvFullTransform, 0,
                  (D3DXMATRIX*)&mFullTransform);
// → reinterpret_cast<D3DXMATRIX*>(&mInvFullTransform)
```

### Numeric truncation:
```cpp
// device.cpp:365
float factor = float(dwPrecacheFrame) / float(dwPrecacheTotal);
// → static_cast<float>(dwPrecacheFrame) / static_cast<float>(dwPrecacheTotal)

// device.cpp:739
BOOL fMinimized = (BOOL)HIWORD(wParam);
// → static_cast<BOOL>(HIWORD(wParam))
```

### Function-pointer disambiguation (Lua bindings):
```cpp
// alife_simulator_script.cpp:593
(CSE_ALifeDynamicObject *(*)(const CALifeSimulator*, ALife::_OBJECT_ID))(alife_object)
// This stays — function pointer syntax is already the most explicit form available.
```

**Classification:** Mechanical for straightforward numeric/pointer casts.
Technical for function-pointer disambiguation (keep as-is). ~400 ambiguous
cases flagged for human review.

---

## 4. Loop Style — Index vs Range-For

**Scale:** 2,454 index-for, 114 range-for (21:1 ratio)

### Dominant index loop:
```cpp
// device.cpp:195–196
for (u32 pit = 0; pit < device->seqParallel.size(); pit++)
    device->seqParallel[pit]();
// → for (auto& fn : device->seqParallel) fn();
```

### Iterator loop:
```cpp
// Xr_ini.cpp:186–189
RootIt I = DATA.begin();
RootIt E = DATA.end();
for (; I != E; ++I)
    xr_delete(*I);
// → for (auto* sect : DATA) xr_delete(sect);
```

### Non-convertible (index used for arithmetic):
```cpp
// device.cpp:394
for (int pBend = 1; pBend < _min(16, (s32)ps_ssfx_grass_interactive.y + 1); pBend++)
// Index pBend is accessed as GData.prev_pos[pBend].set(...) — needs std::array first
```

**Classification:** Mechanical for ~1,500 loops. ~954 need stay as-is or
are textually non-trivial.

---

## 5. Boolean Types — `BOOL` vs `bool`

**Scale:** 14,810 `BOOL` across engine. `bool` is minority.

### Global state as BOOL:
```cpp
// device.cpp:42
ENGINE_API BOOL g_bRendering = FALSE;

// FTimer.h:192
extern XRCORE_API BOOL g_bEnableStatGather;
```

### Virtual overrides returning BOOL:
```cpp
// ai_stalker.h:199
virtual BOOL net_Spawn(CSE_Abstract* DC);
// Should be: bool net_Spawn(CSE_Abstract* DC)
```

### Member variables mixing bool and BOOL:
```cpp
// base_monster.h:197–198 (bool — modern)
bool m_force_real_speed;
bool m_script_processing_active;

// base_monster.h:85–86 (BOOL — legacy virtual override)
virtual BOOL renderable_ShadowReceive() { return TRUE; }
virtual BOOL net_Spawn(CSE_Abstract* DC);
```

### Cross-contamination pattern:
```cpp
// PHElement.h:158
return !!m_flags.test(flActive);
// The !! double-bang is to convert Flags8::test() returning BOOL to bool
```

### Bright spot — new code uses bool:
```cpp
// device.h:46
bool b_fsr2_in_game = false;

// stalker_animation_manager.h:59
bool m_no_move_actual;
```

**Classification:** Needs review per-site. Internal code → `bool`. Win32
callbacks (`WNDPROC`, `DllMain`) → keep `BOOL`. Engine virtual interfaces
(`ISheduled`, `IGame_Level`) → decide per-interface.

---

## 6. Enums — `enum` vs `enum class`

**Scale:** ~700 plain enums, **zero** `enum class`

### Anonymous constant enums:
```cpp
// xrCDB.h:56–62
enum {
    S_READY = 0,
    S_INIT = 1,
    S_BUILD = 2,
    S_forcedword = u32(-1)
};
// → inline constexpr int S_READY = 0; etc. OR keep (well-understood idiom)
```

### Named unscoped enum:
```cpp
// Xr_ini.cpp:715
enum InsertType { Override, Base, Parent };
// → enum class InsertType { Override, Base, Parent };
```

### Bitmask anonymous enum:
```cpp
// PHElement.h:53–62
enum { flActive = 1 << 0, flActivating = 1 << 1, ... };
// Keep plain — bitwise ops on enum class require static_cast for each | & ~
```

### Forward-declared namespace enums:
```cpp
// ai_stalker.h:46
namespace MonsterSpace { enum EMovementDirection; };
```

### Lua boundary (explicit int cast already present):
```cpp
// level_script.cpp:2265–2272
class_<enum_exporter<ETraceTarget>>("ETraceTarget")
    .enum_("trace_targets")[
        value("Actor", int(ETraceTarget::TT_ACTOR)),
        // ...
    ];
// Converting ETraceTarget to enum class just makes the int() cast required.
```

**Classification:** Needs per-enum review. Grouped by header file.

---

## 7. `constexpr` — Near Absence

**Scale:** 35 uses total. Math headers have 10, render backend has 1.

### Current — runtime `const`:
```cpp
// math_constants.h:14–32
const float EPS_S = 0.0000001f;
const float EPS  = 0.0000100f;
const float M_PI = 3.14159265358979323846f;
// → constexpr float EPS_S = 0.0000001f;
```

### Current — `#define` numeric constant:
```cpp
// PHElement.h:54 // inside anonymous enum{...}
// → inline constexpr int flActive = 1 << 0;
```

### Bright spot — existing constexpr:
```cpp
// vector.h:17–28
template <class T>
inline constexpr T _lerp(const T& _val_a, const T& _val_b, const float& _factor) {
    return (_val_a * (1.0f - _factor)) + (_val_b * _factor);
}

// vkFrame.h:4
static constexpr int VK_FRAMES_IN_FLIGHT = 2;
```

**Classification:** Mechanical. Add `constexpr` to every `const float`/`const int`
in headers and `static const` in class definitions.

---

## 8. `override` — Inconsistent Adoption

**Scale:** 752 `override` uses, but thousands of `virtual` without it.

### Missing — AI base class:
```cpp
// base_monster.h:85
virtual BOOL renderable_ShadowReceive() { return TRUE; }
// → BOOL renderable_ShadowReceive() override { return TRUE; }
```

### Missing — engine interface:
```cpp
// ai_stalker.h:191
virtual void Load(LPCSTR section);
// → void Load(LPCSTR section) override;
```

### Correct — sound render (bright spot):
```cpp
// SoundRender_TargetA.h — full override discipline
```

**Classification:** Mechanical. Add `override` to every function that
overrides a base-class `virtual`. `clang-tidy modernize-use-override`.

---

## 9. `noexcept` — Virtually Nonexistent

**Scale:** 9 uses total.

### Missing on getters:
```cpp
// device.cpp:731
bool CRenderDevice::Paused()
// → bool CRenderDevice::Paused() noexcept

// stalker_animation_manager.h — all getters
```

### Missing on destructors:
All destructors are implicitly `noexcept` in C++11+, but explicit marking
is documentation. The `xr_delete` dispatcher (`xr_special_free`) uses
`try/catch(...)` which would be eliminated by `noexcept` destructors.

**Classification:** Mechanical. Add `noexcept` to all getters, destructors,
and swap functions.

---

## 10. Threading — `volatile` vs `std::atomic`

**Scale:** ~20 `volatile` inter-thread variables

### Active correctness bug:
```cpp
// device.h:392
volatile BOOL mt_bMustExit;     // ← WRONG: no atomicity, no ordering

// device.cpp:594
mt_bMustExit = TRUE;            // write from thread A

// device.cpp:596
while (mt_bMustExit)            // read from thread B — DATA RACE
    Sleep(0);
```

### Also affected:
```cpp
// device.cpp:169
volatile u32 mt_Thread_marker = 0x12345678;

// xrSyncronize.h — xrCriticalSection uses volatile flags
```

### Fix:
```cpp
// device.h:392
std::atomic<bool> mt_bMustExit{false};

// device.cpp:594
mt_bMustExit.store(true, std::memory_order_release);

// device.cpp:596
while (mt_bMustExit.load(std::memory_order_acquire))
    Sleep(0);
```

**Classification:** Needs review per variable. Use `memory_order_relaxed`
if only atomicity is needed (no ordering constraints), `acquire/release`
for signalling patterns.

---

## 11. Thread Safety — Manual Lock Management

### Non-RAII critical section pattern:
```cpp
// device.cpp:180–188 (mt_Thread)
device->mt_csEnter.Enter();
// ... work ...
device->mt_csLeave.Leave();
```
If an exception or early return path skips `Leave()`, the mutex stays
locked — deadlock on next iteration.

### Fix:
```cpp
std::unique_lock<decltype(device->mt_csEnter)> lock(device->mt_csEnter);
```
Requires `xrCriticalSection` to expose a `lock()`/`unlock()` API matching
`BasicLockable`, or wrap in an adapter.

**Classification:** Needs review. ~150 `Enter()`/`Leave()` pairs across
device.cpp, PHShell.cpp, xrSyncronize.cpp.

---

## 12. Container Wrappers — `xr_vector` etc.

**Source:** `_stl_extensions.h:158–224`
**Scale:** Hundreds of uses across all subsystems.

### Wrapper pattern:
```cpp
template <typename T, typename allocator = xalloc<T>>
class xr_vector : public std::vector<T, allocator> {
public:
    u32 size() const { return (u32)inherited::size(); }    // narrowing!
    void clear_not_free() { inherited::erase(inherited::begin(), inherited::end()); }
};
```

### `size()` narrowing — truncation risk on x64:
```cpp
// If std::vector has 4,000,000,001 elements (well within size_t on x64),
// u32 size() returns 1 — silent truncation.
```

### `xalloc<T>` — custom allocator (lines 72–123 of _stl_extensions.h):
```cpp
template <class T>
struct xalloc : public std::allocator<T> {
    // ... placement new with C-style cast ...
    ::new((void*)p) T(_Val);    // → static_cast<void*>(p)
};
```

**Classification:** Architectural for migration. The `clear_not_free()`
idiom (retain capacity, destroy elements only) is used in render-frame
reuse buffers and has no `std::vector` equivalent.

---

## 13. String Types — `shared_str` vs `std::string`

**Source:** `xrstring.h:14–266`

### Interned string — struct hack:
```cpp
// xrstring.h:17
struct str_value {
    u32 dwReference;
    u32 dwLength;
    u32 dwCRC;
    str_value* next;
    char value[1];          // ← pre-standard flexible array member
};
```

### Pointer-equality comparison:
```cpp
// xrstring.h:171–174
IC bool operator==(const shared_str& a, const shared_str& b) {
    return a._get() == b._get();    // O(1) pointer compare, not strcmp
}
```

### Fixed stack buffers everywhere:
```cpp
// _types.h:57–67
typedef char string16[16];
typedef char string256[256];
typedef char string1024[1024];
typedef char string_path[2 * _MAX_PATH];
```

### Usage in console commands:
```cpp
// xrEngine/xr_ioc_cmd.h:310
string256 msg;
xr_sprintf(msg, "Main thread stalled: no frame for %.0f seconds", ...);
```

**Classification:** Architectural. `shared_str` interning provides
deduplication and O(1) comparison that `std::string` cannot match.
Needs benchmark before migration decision.

---

## 14. Custom RTTI — `smart_cast`

**Source:** `xrServerEntities/smart_cast.h:5` (1 line)
**External lib:** `Externals/FastDynamicCast-git/fast_dynamic_cast.h` (MIT, v1.6)
**Scale:** 3,305 uses

### Definition:
```cpp
// smart_cast.h
#include <fast_dynamic_cast.h>
#define smart_cast fast_dynamic_cast
```

### Usage:
```cpp
// ai_stalker.cpp:1733
CWeaponStatMgun* stm = smart_cast<CWeaponStatMgun*>(holder);
if (stm) { ... }
```

### Used internally by xr_delete for polymorphic types:
```cpp
// xrMemory_subst_msvc.h:165
void* _real_ptr = fast_dynamic_cast<void*>(ptr);  // get adjusted base for MI
```

**Classification:** Architectural. Precomputed offset tables avoid the
RTTI hierarchy walk. Benchmark `fast_dynamic_cast` vs `dynamic_cast` on
the engine's deep MI chains (monsters inheriting through 6+ levels)
before deciding.

---

## 15. Preprocessor Legacy — `IC`/`ICF` Macros, `#pragma pack`

### `IC` = `__forceinline` on MSVC:
```cpp
// PHElement.h:78
IC void UpdateInterpolation();

// xrCDB.h:146
ICF void ray_options(u32 f);
```
`__forceinline` is a hint on MSVC (ignored at -O0, aggressive at -O2).
Modern C++ `inline` is the portable equivalent.

### `#pragma pack(push,8)` for cross-module ABI:
```cpp
// xrCDB.h:24
#pragma pack(push,8)
// ... class definitions ...
#pragma pack(pop)
```

### `#pragma optimize("s",on)` for Lua binding files:
```cpp
// actor_script.cpp:16
#pragma optimize("s",on)
```
Tells MSVC to favour size over speed for this translation unit.
Only in `*_script.cpp` files.

**Classification:** Medium-term cleanup. Removing `IC`/`ICF` is safe
(modern inliner makes its own decisions). `#pragma pack` needed for ABI
compatibility with existing saves/network packets.

---

## 16. Custom Allocator in `xrCDB`

**Source:** `xrCDB/alloc.h:7–53`

### Custom macros mirroring xr_new/xr_delete:
```cpp
#define CNEW(type)        new (CMALLOC(sizeof(type))) type
#define CDELETE(ptr)      cdelete(ptr)
#define CFREE(ptr)        Memory.mem_free(ptr)
#define CMALLOC(size)     Memory.mem_alloc(size)
#define CALLOC(type,count) (type*)Memory.mem_alloc(count*sizeof(type))
```

### Polymorphic-aware destruction:
```cpp
// alloc.h:44–51
template <class T> IC void cdelete(T*& ptr) {
    if (ptr) {
        cspecial_free<is_polymorphic<T>::result, T>()(ptr);
        ptr = NULL;
    }
}
```
This duplicates `xr_special_free` from `xrMemory_subst_msvc.h` — a
copy-paste that would be eliminated by a unified `unique_ptr` approach.

**Classification:** Architectural. Part of the pool-allocator consolidation.
