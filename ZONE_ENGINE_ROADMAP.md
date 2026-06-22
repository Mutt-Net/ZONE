# Z.O.N.E Engine Roadmap — Reclaim → Stabilise → Network

**Status:** 2026-06-21. Opened after the standalone extraction (the fork boots and
plays as `B:\STALKER-ZONE`, ~2× GAMMA frametime, render looking good post AA+exposure
tune). This is the post-fork-assembly engine program.

## The goal (read this first, it reorders everything)

This is **not** a public release. It is the **white whale: real S.T.A.L.K.E.R. co-op**,
for Mutt and the people he plays with, done properly — no "good enough," no shipping
to flex. The fork already beats GAMMA; public approval is not the metric. The metric
is: *a seriously unique thing we can actually play together.*

That reframes the entire engine track. The deep renderer tech is **not visual polish**
— it is **resource reclamation to fund the netcode**. Networking is the destination;
everything before it exists to create the CPU / GPU / VRAM / bandwidth headroom the
network layer will spend. Hence the order:

> **Reclaim resources → stabilise the base → build the network layer.**

You cannot bolt N-client state-sync + server-side alife onto an engine already
saturated at 2×; it will never hold frames. Free the budget first, then spend it.

## The resource ledger (why each item is in, and first)

Networking's appetite, and what pays for it:

| Networking cost | The hard reality | Funded by |
|---|---|---|
| **CPU** | host runs authoritative alife + AI + physics for *all* clients, then serialises deltas. STALKER alife is already CPU-heavy single-player; ×N is brutal. | **Vulkan** (lower driver overhead + threaded submission), GPU-driven rendering, modern occlusion culling (move render-thread + cull work off CPU) |
| **Bandwidth** | the genuine white-whale problem — STALKER's world/alife state is *enormous* and dynamic; full sync is infeasible. | interest management + delta compression (netcode), enabled by having CPU spare to compute them |
| **VRAM / streaming** | N players' worth of loaded world + the authoritative server copy | virtual texturing (tile-stream vs whole textures) |
| **GPU** | rendering for more simultaneous viewpoints/effects | temporal upscaling (render low, present high) |

Every perf item below maps to a line in this ledger. That's the gate for "is it worth
building": does it reclaim a resource networking needs.

---

## Phase E0 — Render-API foundation (decide before E1)

Vulkan vs DX12 is **not** a backend detail — it's the foundation E1 builds on; choosing
wrong means cutting the deep tech twice. And for this program it maps straight onto the
goal:

- **Vulkan is itself a CPU-reclamation item** — lower driver overhead + multi-threaded
  command-buffer recording = CPU back, the same ledger line as GPU-driven rendering, and
  CPU is the netcode lever. If the VK backend genuinely threads submission, it's an E1
  item in its own right.
- **Cleaner GPU-driven target** — bindless (descriptor indexing), indirect draws, compute
  (the E1.2/E1.3 techniques) are more capable on Vulkan than the DX11-era shared path.
  Neither backend has this infra today, so build it on the better API.
- **Linux / Steam Deck for friends** — co-op with the people you play with; Vulkan opens
  native Linux/Proton, DX12 doesn't. Directly serves *who this is for*.

**Current state (survey):** both DX12 (`xrRenderDX12`+R5) and Vulkan (`xrRenderVK`+R5VK)
are thin renderer-variant layers over shared `xrRenderPC_R4`/`xrRenderDX10` logic + HW
backends; `AnomalyVulkanAVX2.exe` + its `.pdb` ship in the standalone; no bindless/indirect
infra on either yet.

**Resolved (Mutt, 2026-06-21):** the API is **Vulkan**, being built as a **real
threaded backend** (not a shim) — exactly the CPU/netcode lever this program needs. It
is **not yet functional**; it was deferred mid-build for more fundamental architecture
work. So E0 is not a decision, it's a **build task: finish the threaded Vulkan backend.**

**E0 = complete the Vulkan backend.** Acceptance:
- Fork boots, plays, and is visually correct on `AnomalyVulkanAVX2.exe` (feature parity
  with the DX12 path: SSAO, native BC7, no missing render).
- Threaded command submission actually exploited (the CPU win is *present*, measured —
  CPU-profile the Rostok run DX12 vs VK; VK should reclaim CPU).
- Once green, the DX12 path becomes legacy/fallback and all E1+ work targets Vulkan.

**Why it was deferred (resolved, Mutt 2026-06-21):** Vulkan *was* the big piece — and it
had too many unknowns because **the shape of Z.O.N.E wasn't known yet**: you can't build
an engine to support a game you haven't defined. The fork assembly answered that. We now
know exactly what Z.O.N.E is — owned modules, the kept asset set, the render surface the
standalone actually touches, and the whole omitted stack it does *not* need. So Vulkan is
no longer a blind general port of all of xray; it's **purpose-fit: build a Vulkan engine
that supports what Z.O.N.E uses, and fill the gaps as necessary** — the same
build-to-the-known-surface, handle-gaps-as-they-surface discipline that carried fork
assembly, now applied to the engine.

**First move — E0.0: the Z.O.N.E render-requirements spec.** Derive, from the standalone,
the bounded render surface the Vulkan engine must cover: the shaders/features/asset
formats the fork actually uses (MUST support), vs the omitted shader/weather/ssfx stack +
dead renderer paths (can SKIP). That spec is the Vulkan build's target and its gap-list —
it turns "port xray to Vulkan" (unbounded) into "make these N features run on threaded
Vulkan" (finite). Then E0.1+ builds/finishes the backend against it.

## Phase E1 — Performance reclamation (the budget)

Engine work, `engine/` submodule, built at ARDOUGNE. Sequenced by dependency then by
CPU-reclaim value (CPU is where co-op dies).

1. **Motion-vector / velocity buffer + camera jitter** *(foundation)* — **STARTED 2026-06-22.**
   Unlocks **both** TAA (E2) and temporal upscaling (E1.4); also retires the `r2_aa` ghost
   (a broken temporal AA — see [[vk-r2aa-ghost]], currently `r2_aa off`).
   **Survey result — most of the scaffold already exists** (R4, built in the D3D11 interop
   path for now; ports to native VK at E0.2):
   - RTs present: `rt_ssfx_motion_vectors`, `rt_ssfx_prev_frame` (history), `rt_ssfx_taa`,
     `rt_ssfx_prevPos` (`r4_rendertarget.h:212-216`); `phase_ssfx_taa` still wired
     (`phase_combine.cpp:576`, gated on the shader existing + `ps_ssfx_taa.x>0`).
   - Reprojection matrices computed every frame: `Matrix_previous`/`Matrix_current`/
     `m_saved_viewproj` (`phase_combine.cpp:91-93`). `jitter.h` is the *old AA dither*
     textures, NOT TAA jitter — the Halton sub-pixel jitter is the real net-new bit.
   **Net-new to write:** (a) velocity-gen shader — reconstruct world pos from `rt_depth`,
   reproject via `Matrix_previous`, write screen velocity into `rt_ssfx_motion_vectors`;
   (b) Halton(2,3) projection jitter per frame; (c) TAA resolve shader — blend current vs
   reprojected history (`rt_ssfx_prev_frame`) with neighbourhood clamp. These are the
   `r3\ssfx_taa*.ps` the log reports stubbed — writing them lights up the existing pipeline.
   Careful blind shader work (no live shader test) — a focused build, not a tail-end one.
   **Pipeline mapped** (`rendertarget_phase_smaa.cpp:102 phase_ssfx_taa`, `USE_DX11`) — a
   wired 3-pass chain on `s_ssfx_taa->E[0/1/2]`, all RTs/copies already in place:
   - `E[0]` velocity/prepare → `rt_ssfx_accum`, then `CopyResource` → `rt_ssfx_taa`.
   - `E[1]` TAA resolve → `dest_rt` (`rt_Color`/`rt_Generic`), then copy → `rt_ssfx_prev_frame`
     (the history that feeds next frame).
   - `E[2]` sharpen → `rt_Generic_0`, const `taa_setup = ps_ssfx_taa`.
   So the implementation is exactly: write the three `r3\ssfx_taa*.ps` to match this contract
   (velocity from `rt_depth`+`Matrix_previous`; resolve = current vs reprojected history with
   neighbourhood clamp; sharpen) + add Halton jitter feeding `Matrix_previous`. Then flip
   `ps_ssfx_taa.x>0` and turn `r2_aa off`. Write the shaders against this spec next session.
   **Crux (deeper than a drop-in, found 2026-06-22):** `rt_ssfx_motion_vectors` is bound as
   MRT slot 3 of the scene g-buffer (`r__dsgraph_render.cpp:612`) but fed by the *omitted* ssfx
   scene-shader `SV_Target3` velocity output — bound-but-unfed. The proven `ssfx_taa*.ps` (GAMMA
   SSS mod 190, `common.h`-only includes) are droppable but consume that empty buffer. So real
   E1.1 = a multi-file feature build: (1) a self-contained **camera-velocity pass** (new
   blender+phase+shader: reproject `s_position` via `Matrix_previous` → screen velocity; covers
   the camera motion behind the ghost, skips the deep per-object scene-shader route) to fill
   `rt_ssfx_motion_vectors`; (2) re-include the 3 `ssfx_taa*.ps`; (3) Halton jitter; (4) config
   flip. Interconnected, testable only as a whole — a focused multi-cycle build, not tail-end.

2. **GPU-driven rendering** *(biggest CPU reclaim — the netcode lever)*
   Indirect draws + GPU-side submission and culling. Moves the per-draw CPU cost off
   the render thread → CPU back for the authoritative server sim. Largest E1 effort,
   largest payoff for co-op.

3. **Modern occlusion culling (HiZ / GPU)**
   Replaces xray's portal/sector + HOM. Less overdraw, fewer draws → CPU *and* GPU.
   Complements (2); do alongside.

4. **Temporal upscaling (FSR2 / XeSS)** *(GPU headroom)*
   Render at a lower internal res, reconstruct to native. Depends on (1)'s motion
   vectors + depth + jitter. Straight GPU budget; brings a TAA-class temporal pass with it.

5. **Virtual texturing** *(VRAM + streaming I/O)*
   Tile-stream textures vs whole-texture loads. Reclaims VRAM and streaming bandwidth —
   room for N clients' world state. Also the direct fix for last session's frametime-σ
   streaming hitches (NB the standalone already cut σ vs MO2 — VFS overhead gone — so
   re-measure before sizing this). Largest streaming-system rewrite.

**E1 exit:** measurable CPU + GPU + VRAM headroom vs the current standalone baseline,
quantified against the Rostok frametime protocol (`TEST_SCENARIO.md`).

## Phase E2 — Visual identity (the "seriously unique")

Concurrent with / after E1 (shares the temporal foundation). This is the half that has
to be *worth* the white-whale trip, not just functional.

- **TAA** — uses E1.1's motion vectors; closes any residual AA gap above SMAA, tames specular shimmer.
- **PBR material system** — biggest visual jump, biggest rework (renderer is pre-PBR).
- **Clustered lighting** — efficient many-dynamic-lights; underpins PBR + volumetrics.
- **Volumetric fog** — atmosphere; part of the ZONE weather identity.
- **Material layering + height-blended terrain** — authoring/terrain fidelity; lowest priority.

## Phase E3 — Stabilise (the base the netcode sits on)

A crash on a solo run is a desync nightmare in co-op. Lock the base down before the
network layer.

- **The reload hang** (open) — silent 60 s stall on save reload; not 236/418 (gone);
  symbols blocked locally. Needs the engine PDB to symbolise, or a fork-general-vs-
  standalone bisect. **First E3 item.**
- Full-playthrough hardening; flush remaining coupling stragglers (`profile_check` covers the static class).
- Deterministic-enough sim where networking will demand it (identify non-determinism early).

---

## Phase N — Networking (the white whale)

Its own program. The hard part is not "send packets" — it's that xray/Anomaly is
single-player to the bone: alife, the AI scheme stack, the save system, none of it is
networked or built to be. Sub-structure, to be detailed when E1–E3 land:

- **N0 — Architecture.** Authority model (server-authoritative listen-server is the
  realistic target for a friends co-op, not P2P or dedicated). Define the trust boundary.
- **N1 — Transport + actor sync.** Connection, the two actors moving/shooting in one
  world with prediction + reconciliation. The "can we both walk around Cordon" proof.
- **N2 — World/alife state sync** *(the whale)*. Server-authoritative alife; **interest
  management** (clients only get state near them) + **delta compression** — full-world
  sync is infeasible, this is the make-or-break problem.
- **N3 — Systems parity.** Combat, economy/loot, survival, anomalies — all the owned
  ZONE domains made multiplayer-correct. The clean owned modules help here (we control them).
- **N4 — Persistence.** Co-op save/load of a shared world.

Feasibility is honest-but-open: it's plausibly bigger than everything built to date,
and it's why E1's CPU/bandwidth reclamation comes first. "It can be done, so it will be"
— the roadmap's job is to make the order it gets done in legible.

---

## Workflow & cadence

- Engine source = `engine/` submodule (xray-monolith). **The full loop runs locally now
  (proven 2026-06-21)** — no ARDOUGNE hand-back needed for the Vulkan path: VS 2022
  BuildTools + the Vulkan SDK build it here. Loop: cut code → `cmake --build
  _build\MSVS.MSVC.Ninja --config RelWithDebInfo --target Anomaly.Vulkan -- -k 0` (via
  `vcvars64`) → copy `AnomalyVulkan.exe` + `dxcompiler.dll` to `B:\STALKER-ZONE\bin` →
  launch → read `appdata\logs\xray_*.log`. **Use `--target Anomaly.Vulkan`** — the legacy
  R1/R2/R3 renderers don't compile on this box's Windows SDK 10.0.26100 (`d3dcommon.h`
  redefinitions), but each Anomaly exe links only its own renderer, so the Vulkan exe
  (R5VK only) is unaffected. ARDOUGNE remains the canonical full-renderer build.
- Each E1 item ships with a **before/after resource measurement** — the ledger is the
  acceptance test, not vibes.
- Config-lane wins (already banked: SMAA, exposure tune) don't need a build; engine-lane
  items do.

## Current state / immediate next

Standalone runs, 2× GAMMA, AA + exposure tuned. **Next concrete step: resolve E0 —
the render-API foundation (Vulkan vs DX12).** Everything downstream (E1.1 velocity
buffer → E1.2 GPU-driven rendering → the netcode CPU budget) builds on that choice, so
it's the one decision that can't be deferred. Once E0 lands, E1.1 (velocity/motion-vector
buffer + jitter) is the first code on the chosen API.
