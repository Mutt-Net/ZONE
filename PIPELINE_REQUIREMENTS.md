# Z.O.N.E Texture Upscale Pipeline — Output Requirements (handoff spec)

Status: 2026-06-13. Companion to the engine native DDS loader (Phase 8 prep).
This specifies **what the pipeline must emit** so output loads correctly in the
ZONE engine. It is an *upscale-in-place* spec: take GAMMA's existing textures,
raise resolution, preserve role and channel meaning — **not** a re-authoring
into new PBR maps (that needs engine shader work not yet scoped; see §11).

---

## 1. The contract (what the engine loads)

The ZONE engine ships a native DDS loader (DX11 + DX12-via-11on12 today; Vulkan
later reuses the same parser). It accepts:

- **DDS container** with the **DXT10 extended header** (`DDS_HEADER_DXT10`,
  explicit `dxgiFormat`). Also accepts legacy-FourCC DDS for GAMMA's untouched
  originals, but **pipeline output should always be DXT10** (see §3).
- Block-compressed formats: **BC7, BC6H, BC5, BC4, BC1/BC2/BC3**, plus
  uncompressed RGBA.
- A full **mip chain**. The engine LOD-skips by dropping top mips at load
  (texture-quality setting), so mips MUST be present.
- 2D textures (the bulk). Cubemaps/arrays: keep as-is for now (engine still
  loads legacy cube DDS via the old path); do not convert cubes in v1.

---

## 2. Color space — UNORM, gamma in shader

The engine samples textures as **UNORM** and applies gamma correction in-shader
(SRVs use the texture's own format, no `_SRGB` view). Therefore:

- **Tag color textures `*_UNORM`, never `*_UNORM_SRGB`.** State it explicitly in
  the DXT10 `dxgiFormat`.
- **Generate mips in linear space** even though the format is UNORM: the stored
  bytes are gamma-encoded (sRGB) display values, so downsample as
  decode-sRGB → average → re-encode-sRGB, or your color mips darken. Most
  encoders have an "sRGB-aware mip" / "treat source as sRGB" flag — use it for
  color, **off** for normal/data maps.

---

## 3. Container & format by texture role

Always emit **DXT10-header DDS**. Pick `dxgiFormat` by role:

| Role | Channels | Format | Notes |
|---|---|---|---|
| Albedo / diffuse / UI / decal (with or without alpha) | RGB(A) | **BC7_UNORM** | BC7 handles alpha well; universal color answer |
| Normal / `_bump` | see §4 | **BC7_UNORM** (preserve layout) | x-ray packs more than XY here — do NOT re-pack to BC5 blindly; §4 |
| `_bump#` (detail/material mask) | RGBA | **BC7_UNORM** | x-ray-specific channel meaning; preserve, upscale, don't re-author |
| Single-channel (height, gloss, AO, mask) | R | **BC4_UNORM** | half the size of BC7, no chroma to lose |
| Pure 2-channel tangent normal (only if confirmed XY-only) | RG | **BC5_UNORM** | only if §4 confirms the texture is XY-only |
| HDR source (rare: sky, light) | RGB half/float | **BC6H_UF16** | only if the source is genuinely HDR; most are LDR → BC7 |

Default when unsure: **BC7_UNORM**. It's the quality target and the whole point
of upscaling.

---

## 4. Normal / bump maps — read carefully (the one real gotcha)

x-ray's `_bump` / `_bump#` pairing is **not** a standard tangent-space normal
map — it packs normal + gloss/height/material data in an engine-specific layout,
and the shader interprets it. For an *upscale*, that means:

1. **Preserve the existing channel layout and meaning.** Do not assume RGB=XYZ
   normal. Do not convert `_bump` to a 2-channel BC5 unless a per-texture
   analysis confirms it is XY-only (most are not — keep BC7, preserve channels).
2. **Do not upscale normal/data channels as if they were color.** A photographic
   ML upscaler trained on color will denormalize vectors and wreck lighting.
   Either use a normal-aware path or upscale then **renormalize** the
   vector-bearing channels.
3. **Mips for normals: renormalize per level**, and generate in **linear** (mip
   sRGB flag OFF). Naive averaging shrinks the normals and flattens lighting at
   distance.
4. **Keep the `_bump` / `_bump#` filename pairing intact** (§6) — the engine
   resolves them by name.

If in doubt, **leave a texture's `_bump#` untouched and only upscale the base +
`_bump`**, or skip normals in the first bulk pass and do color-only first (color
is the bulk and the lowest-risk win).

---

## 5. Mipmaps & dimensions

- **Full mip chain down to 1×1.** Required (engine LOD-skips via mips).
- **Dimensions multiple of 4** (BC compresses 4×4 blocks). **Power-of-two
  strongly preferred** (clean mip chain; x-ray expects it for most world
  textures). UI textures may be NPOT but must still be ×4.
- **Max dimension cap is a VRAM decision (§11).** Suggested starting policy:
  world/common 1K–2K, hero/character 2K, never exceed 4K. Confirm against the
  VRAM budget before bulk run (GAMMA already runs ~3.9/7.2 GB at the Bar).
- Mip filter: box or Kaiser/Lanczos for color (linear space); renormalize for
  normals (§4).

---

## 6. Naming & directory structure — preserve exactly

- The engine resolves textures by **path + name**; output must mirror input
  paths and filenames **exactly** (case-insensitive, but keep them stable).
- Preserve semantic suffixes: **`_bump`, `_bump#`** must keep their exact names
  and pairing. Do not rename, merge, or drop either of a pair.
- Output `.dds` extension, same relative path under `gamedata\textures\`.

---

## 7. What NOT to touch (exclude list — confirm before run)

- **UI / fonts / HUD glyph atlases** — sized/aligned to the UI layout; upscaling
  can break spacing. Exclude unless individually validated.
- **Detail / terrain-tiling textures** — tiling and detail-scale constraints;
  test a few before bulk.
- **Already-special engine textures** — `ed\ed_*` dummies, LUTs, lookup/data
  textures (e.g. `lut_`, gradient ramps), `*_nm` data masks. These are data, not
  imagery — upscaling corrupts them.
- Anything whose pixels are **data, not a picture** (masks, noise, LUTs).

---

## 8. Acceptance test (before the bulk grind)

Produce **two** representative samples and load them in-game:
1. One **albedo** texture → BC7_UNORM, DXT10, full mips. Verify crisp, correct
   color/brightness (no darkening = mips done in linear), alpha intact.
2. One **`_bump`** normal → per §4. Verify lighting looks correct at near and
   far (far = mip renormalization working), not flattened or shimmering.

If both pass, the loader↔pipeline contract is proven and the bulk run is safe.
Hand me one BC7+DXT10 sample and I'll confirm it against the engine loader.

---

## 9. Encoder settings checklist (concrete knobs)

- Container: **DDS, force DXT10 header**, explicit `dxgiFormat`.
- Color: `BC7_UNORM`, **sRGB-aware mips ON**, full mip chain.
- Normal/data: `BC7_UNORM` (preserve layout) or `BC4`/`BC5` per §4, **sRGB mips
  OFF**, renormalize normals per mip.
- Mip filter: Kaiser/box (color), renormalize (normal).
- Dimensions: pad/scale to ×4, prefer POT, cap per §5.
- Block compressor quality: max/slow for BC7 (offline batch — quality over
  speed; you're doing this once).
- Preserve path + filename + `_bump`/`_bump#` pairing.

---

## 10. Throughput / handoff notes

- This is a one-time offline batch — **favor quality over encode speed** on the
  BC7 compressor.
- The grind is unattended: kick it off, get notified on completion (the bulk run
  itself needs no human in the loop once the contract above is locked).
- Validate the **exclude list (§7)** and the **max-dimension cap (§11)** before
  the first full run — those are the two cheap-to-decide, expensive-to-redo
  knobs.

---

## 11. Open decisions (resolve before bulk run)

1. **Max dimension cap** — VRAM-bound; pick per role (§5). *Owner: Riley.*
2. **Normal/bump strategy** — color-only first pass, or include `_bump` with the
   §4 discipline. Recommendation: **color-only first** (bulk, low-risk), normals
   as a deliberate second pass. *Owner: Riley + engine (§4 spec finalizes once
   the loader is proven on real `_bump` data).*
3. **PBR vs legacy material model** — §6 of `ZONE_architecture.md` aspires to
   full PBR (albedo/normal/roughness/metallic). That needs **engine shader
   work** the current renderer doesn't have. This pipeline is **upscale-to-
   current-model**, not PBR re-authoring. Treat PBR as a separate future track,
   not a Phase 8 pipeline requirement. *Owner: Riley — confirm this framing.*
4. **Exclude list (§7)** — confirm the data-texture and UI exclusions against the
   real GAMMA texture set. *Owner: Riley / pipeline operator.*
