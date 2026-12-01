# Single-Cell Building Visual Variants (`ENABLE_FACADE_STYLES`)

Single-cell (1×1) building variants derive solely from existing persisted `styleSeed`, `zoneType`, `level`, and district architectural theme (`DistrictService` / `VisualConfig.ARCH_THEMES`). Variants never create new persisted IDs, schema fields, capacities, prices, or simulation behavior.

## Default-OFF Rollout & Baseline Guarantee

- **Feature flag:** `ReleaseConfig.ENABLE_FACADE_STYLES = false` (default OFF in `src/shared/ReleaseConfig.luau`).
- When `ENABLE_FACADE_STYLES` is `false`, `FacadeStyle.describe(false, ...)` returns `nil`, and `BuildingVisualFactory.build` leaves roof/canopy finishes, window tones, ornamental trims, and Part geometry identical to the pre-variant baseline.

## Deterministic Seed Mapping (Append-Only)

`FacadeStyle.select(seed, zone, level)` computes a permanent style bucket in `1..6`:

```lua
(math.floor(seed) + (zoneOffset[zone] or 0) + level - 1) % 6 + 1
```

| Zone | `zoneOffset` | Notes |
|---|---:|---|
| `Residential` | `0` | Houses, townhouses, apartments |
| `Commercial` | `2` | Retail shops, canopies, offices |
| `Industrial` | `4` | Workshops, warehouses, factories |

**Append-only stability rule:** Never re-index existing buckets using `#roofFinishes` or `#canopyFinishes`. Any future style buckets beyond `6` must only append under a new selector range so existing saved `styleSeed` cities never shift appearance.

## Variant Palettes & Attributes

When `ReleaseConfig.ENABLE_FACADE_STYLES = true`:
- `roofFinishes[1..6]`: Muted brick-terracotta, slate steel, oxidized copper, sandstone, dark shale, and cool pewter (`BuildingVisualFactory.luau`).
- `canopyFinishes[1..6]`: Six matching commercial awning colors paired by the same bucket index.
- `windowToneShift`: `((bucket - 1) % 3) * 0.06` subtle tint blend toward cool daylight glass.
- `FacadeBucket` attribute (`1..6`) is stamped on the built `Model` for traceability.

## Part Budgets & LOD Tiers

`FacadeStyle.BUDGETS` defines maximum single-cell Part counts per building level (`1..5`) across the three client/server visual quality tiers (`1 = Low`, `2 = Medium`, `3 = High`):

| Level | Low (`1`) Budget | Medium (`2`) Budget | High (`3`) Budget | Low-LOD Behavior |
|---|---:|---:|---:|---|
| 1 | 12 | 18 | 18 | 1 window face, 1 row, 1 col; skips floor bands, balcony, chimney, HVAC |
| 2 | 14 | 24 | 24 | 1 window face, 2 rows, 1 col; skips balcony, chimney |
| 3 | 20 | 46 | 46 | 1 window face, 2 rows, 1 col; skips floor bands, HVAC |
| 4 | 28 | 78 | 78 | 1 window face, 2 rows, 1 col; skips floor bands, balcony, HVAC |
| 5 | 34 | 118 | 118 | 1 window face, 2 rows, 1 col; skips floor bands, balcony, HVAC |

Note: Structural/gameplay-adjacent elements (`Foundation`, `Body`, `TowerTop`, `Entrance`, `InteriorDoor` prompt, `StatusBillboard`) and `Frontage` stay identical across all variants and LODs so pathfinding, zoning inspection, and interior doors remain 100% equivalent.

## Pure-Logic Automated Coverage

- `tests/FacadeStyle.test.luau` verifies fixed `styleSeed` mappings (`90` base checks + extended checks), `describe(false, ...)` returning `nil`, monotonic LOD budgets (`Low <= Medium <= High`), and functional equivalence (`zone`, `level` unchanged across buckets).
- Studio visual review across buckets `1..6` and Low/Medium/High quality tiers remains **Not run** until tested in Roblox Studio.

## Shared building details pilot

ENABLE_BUILDING_REMAKE defaults to false. When enabled, the kit uses the existing body color, saved building seed or stable tile coordinates, level, and road orientation. It adds non-colliding base courses, canopies, glazed bays, cornices, factory roof details and building signs. Completed mega-projects receive the kit through their resulting civic or attraction model. The scaffold and 2×2 office tower use their existing factories.

| Kit category | Added Low | Added Medium/High |
|---|---:|---:|
| Residential levels 1–2 | 2 | 4 |
| Residential levels 3–5 | 3 | 5 |
| Commercial levels 1–3 and offices levels 4–5 | 4 | 6 |
| Industrial levels 1–5 | 6 | 8 |
| Indoor civic and attractions | 4 | 6 |
| Parks | 1 | 1 |

These are additional Part counts. Civic and attraction calls currently use Medium. The existing FacadeStyle table documents the separate zoned-model budgets. Studio counts and silhouette review are pending. Studio exposes RemakeDetailParts on decorated models. Windows use the existing night-glow tag.
