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
| **CPU** | host runs authoritative alife + AI + physics for *all* clients, then serialises deltas. STALKER alife is already CPU-heavy single-player; ×N is brutal. | GPU-driven rendering, modern occlusion culling (move render-thread + cull work off CPU) |
| **Bandwidth** | the genuine white-whale problem — STALKER's world/alife state is *enormous* and dynamic; full sync is infeasible. | interest management + delta compression (netcode), enabled by having CPU spare to compute them |
| **VRAM / streaming** | N players' worth of loaded world + the authoritative server copy | virtual texturing (tile-stream vs whole textures) |
| **GPU** | rendering for more simultaneous viewpoints/effects | temporal upscaling (render low, present high) |

Every perf item below maps to a line in this ledger. That's the gate for "is it worth
building": does it reclaim a resource networking needs.

---

## Phase E1 — Performance reclamation (the budget)

Engine work, `engine/` submodule, built at ARDOUGNE. Sequenced by dependency then by
CPU-reclaim value (CPU is where co-op dies).

1. **Motion-vector / velocity buffer + camera jitter** *(foundation)*
   Net-new — the only temporal infra today lives inside the omitted `ssfx` stack
   (`PrevPos` reprojection in `phase_combine`), which the fork drops for perf. Building
   a standalone velocity buffer + sub-pixel jitter (Halton) unlocks **both** TAA (E2)
   and temporal upscaling (E1.4). Smallest of the E1 items; gates two others. **Start here.**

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

- Engine source = `engine/` submodule (xray-monolith); exes are built from the ARDOUGNE
  working copy. Loop: design + cut code here → build at ARDOUGNE → deploy exe to
  `B:\STALKER-ZONE\bin` → test on the standalone → measure (frametime protocol for E1).
- Each E1 item ships with a **before/after resource measurement** — the ledger is the
  acceptance test, not vibes.
- Config-lane wins (already banked: SMAA, exposure tune) don't need a build; engine-lane
  items do.

## Current state / immediate next

Standalone runs, 2× GAMMA, AA + exposure tuned. **Next concrete step: E1.1 — design the
velocity/motion-vector buffer + camera jitter** in the render path (DX12/R5 → R4/DX10
sources), the foundation that unlocks temporal upscaling and TAA. Then E1.2 GPU-driven
rendering, the CPU lever co-op lives or dies on.
