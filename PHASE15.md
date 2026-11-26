# Phase 15 — Premium Cities: Skylines–Inspired UI

## Summary

CitySimulator’s HUD was redesigned into a compact, professional city-management interface: slim top information bar, bottom construction category dock with contextual tool panel, left-side inspect panel, and restyled notifications. All values and tools remain wired to existing server-authoritative systems.

## Stability / missing-UI root cause (from prior repair)

The earlier baseplate-only / missing-UI failure came from:

1. Server boot failing or delaying before `MapService` + `CityRemotes`
2. Client hard-aborting in `Remotes.getClient()` before `UIController.init`

Phase 15 keeps the hardened `init.client.luau` (timed waits, `pcall` around controllers) and does not introduce a second ScreenGui entry point.

## Files changed

| File | Change |
|------|--------|
| `src/shared/Theme.luau` | CS2-inspired tokens, tighter layout, `applyPanelStyle` |
| `src/shared/IconConfig.luau` | **New** — glyphs + empty `imageId` slots (no invented rbxassetids) |
| `src/client/UI/Components.luau` | **New** — panels, icon buttons, tool tiles, scroll grid |
| `src/client/UI/ConstructionDock.luau` | **New** — category dock + contextual tool grid |
| `src/client/UI/Notify.luau` | Severity accent stripe; same `mount` / `push` API |
| `src/client/Controllers/UIController.luau` | Slim top bar, dock integration, left inspect, Escape |
| `src/client/Controllers/GameplayModeController.luau` | Mode bar offset above dock |
| `PHASE15.md` | This report |

## UI features implemented

- **Top bar:** city name (from save status), treasury, income / expenses / net (from `budget`), population + delta, happiness, day, weather, sim speed, management shortcuts, save status
- **Construction dock:** Select, Roads, Zoning, Buildings, Electricity, Water, Services, Districts, Demolish, Terrain
- **Context panel:** tool name, cost, hint, affordability tint (display-only), cancel
- **Left inspect:** existing selection fields; demolish / close
- **Notifications:** charcoal toasts with severity stripe + dedupe
- **Views:** still available via top-bar **Views** / hotkey `V`
- **Icons:** glyph / color-swatch thumbnails; ImageLabel only if a verified `rbxassetid` is later filled into `IconConfig`

## Connected systems

| Control | Backend |
|---------|---------|
| Category tools | `PlacementController.setTool` / `setRoadType` |
| Money / pop / budget | `CityStateUpdated` / `EconomyUpdated` |
| Sim speed | `SetSimSpeed` |
| Budget / Economy / Stats / etc. | Existing panel toggles + remotes |
| Demolish (inspect) | `Bulldoze` RemoteFunction |
| New District / Create Route | `CreateDistrict` / `commitBusRoute` |
| Undo / Redo | `UndoConstruction` / `RedoConstruction` |

## Limitations

- No custom Roblox image asset IDs were invented; icons are glyphs + swatches until you add verified IDs to `IconConfig`
- Legacy floating toolbars remain under a hidden `LegacyToolHosts` folder for registration/compatibility; primary UX is the dock
- Live Play in Roblox Studio was **not** run from this environment — only `rojo build` + static review

## Studio test checklist

1. Rojo Live Sync connected; Play
2. Output: `[Server] Map + CityRemotes ready` and `[Client] City HUD initialized` / `Phase 15`
3. Baseplate gone; slim top bar shows real money after state arrives
4. Bottom dock visible in Manager mode; click **Roads** → context panel → place a road
5. Zoning / Power / Demolish tools place or remove as before
6. Select a building → left inspect panel appears with utilities/status
7. Esc cancels tool / closes context; second Esc closes panels
8. Respawn: no duplicate `CityHUD`
9. Switch to Citizen (M): construction dock hides; return to Manager: dock returns
10. Insufficient funds: tool tile cost turns red (client hint); server still rejects unaffordable builds
