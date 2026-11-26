# Phase 13 — Advanced Construction, Terrain, Mega-Projects & World Building

## Summary

Phase 13 extends CitySimulator with session undo/redo, staged mega-projects, decorative landscaping, pollution overlay, and a construction context UI — without replacing Phases 1–12 systems.

### Implemented

| System | What shipped |
|--------|----------------|
| **Construction history** | Session undo/redo for road place, zone place, terrain brush. Refunds/recharges money safely; clears on world load. |
| **Mega-projects** | Stadium, Landmark, Convention Center, University Campus, Central Park — paid upfront, staged over sim ticks, complete into real attractions/civics. |
| **Terrain** | Existing grid height tools (raise/lower/flatten/smooth) now record undo history; still refuse brushes over buildings. |
| **Landscaping** | PlantTree tool ($75); trees boost nearby land value; persist in saves; bulldoze removes. |
| **Pollution overlay** | Views → Pollute uses `PollutionScore` from land-value tick (industrial density + policy pollutionHint). |
| **Construction UI** | Mega toolbar (G), construction panel with Undo/Redo, Ctrl+Z / Ctrl+Y, tool descriptions. |
| **Persistence** | Optional `megaProjects`, `megaNextId`, `landscaping` on schema v4 (additive; older saves load unchanged). |
| **Roads / bridges** | Existing Elevated road type + terrain heights remain the bridge/elevated path (no separate tunnel volume). |

### Incomplete / limited

- No full Bézier curved-road editor (straight + multi-waypoint already exist).
- No dedicated tunnel mesh / underground channel (elevated + terrain grading only).
- Copy/paste building configs and move/replace tools not added (would need deeper building transaction API).
- Undo does **not** cover bulldoze, mega-project start, trees, utilities, or civic/attraction place (disabled for those to avoid money dupes).
- History is **session-only** (not saved).
- Live Studio playtest of every acceptance item was not run in this environment; `rojo build` succeeded.

---

## Files created

- `src/server/Services/MegaProjectService.luau`
- `src/server/Services/LandscapingService.luau`
- `src/server/Services/ConstructionHistoryService.luau` (from earlier WIP; completed)
- `src/shared/MegaProjectConfig.luau`
- `PHASE13.md`

## Files modified

- `src/server/init.server.luau` — init + remotes for undo/redo/mega/tree
- `src/server/Services/RoadService.luau` — history + `restoreRoadCell`
- `src/server/Services/ZoningService.luau` — history + `restoreZoneCell`
- `src/server/Services/TerrainService.luau` — history snapshots
- `src/server/Services/BulldozeService.luau` — mega / tree / mega_pad
- `src/server/Services/TourismService.luau` — `spawnCompleted`
- `src/server/Services/PublicServiceService.luau` — `spawnCompleted`
- `src/server/Services/SimulationService.luau` — mega tick + pollution attribute sync
- `src/server/Services/SaveDataService.luau` — export/restore mega + landscaping; clear history
- `src/server/Services/LandValueService.luau` — local pollution + tree bonus
- `src/server/Services/BuildingVisualFactory.luau` — `PollutionScore` attribute
- `src/shared/Remotes.luau`, `Types.luau`, `SaveValidator.luau`
- `src/client/Controllers/UIController.luau`, `PlacementController.luau`

---

## Roblox Studio setup

1. Keep Rojo serving / syncing (`rojo serve` or build → open `.rbxlx`).
2. No new folders required in Studio — services create `MegaProjects` and `Landscaping` under the city folder at runtime.
3. Enable API Services only if you need DataStore saves (unchanged from Phase 5).
4. Play as Manager mode for construction UI.

---

## How to use

| Action | Control |
|--------|---------|
| Mega-projects | Bottom **Mega (G)** → pick project → click origin cell (footprint preview) |
| Plant tree | Mega toolbar → **Tree** → click empty cell |
| Undo / Redo | Construction panel buttons, or **Ctrl+Z** / **Ctrl+Y** (owner only) |
| Terrain | Infra (I) → Raise / Lower / Flatten / Smooth · **+/-** brush size |
| Elevated bridge | Infra → Elevated, or cycle road type to Elevated |
| Pollution view | Views (V) → **Pollute** |

Mega-projects require road access, empty footprint (no zone/road/building), and full cost at start. Progress advances each sim tick; completion notifies and spawns the final attraction/civic.

---

## Save compatibility

- Schema remains **v4**.
- New fields are optional; missing fields default to empty.
- Session undo stacks are cleared on load so undo cannot resurrect pre-load money/objects.
- Failed loads still never auto-save an empty city over valid data (Phase 5 behavior preserved).

---

## Tests performed

| Test | Result |
|------|--------|
| `rojo build` | **Passed** — project built successfully |
| Existing save load in Studio | **Not executed** in this session |
| Live placement / undo / mega staging | **Not executed** — requires Roblox Studio play |

### How to verify in Studio

1. Load an existing city save — confirm roads/zones/money intact.
2. Place a road stretch → Ctrl+Z → road removed and money refunded → Ctrl+Y → road returns and money spent again.
3. Attempt invalid zone → no charge.
4. Start Central Park mega near a road → run sim → after stages, CityPark attraction appears.
5. Plant trees → save → reload → trees present.
6. Views → Pollute → industrial lots show warmer colors after a sim tick.
7. Manager controls (1–6, camera, vehicles) still respond.

---

## Integration notes

- **Roads:** History records cells from successful `placeRoad`; network notify still runs after place/undo restore.
- **Terrain:** Grid height map (not Roblox Terrain API); road Y refreshed after brush/undo.
- **Economy:** All costs server-side; client never submits prices.
- **Districts:** Existing Phase 7/12 policies unchanged; trees add local land-value bonus.
- **Saving:** Mega in-progress sites and tree positions included in export; completed megas become normal attractions/civics.
