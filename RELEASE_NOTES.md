# Release notes

## Unreleased — quality and policy pass

- Added responsive HUD layouts that adapt to the screen’s safe area. Compact screens move city controls into a scrollable menu, and the construction dock and map views keep tools reachable without overlapping the mode bar.
- Polished the city selector, main HUD, and construction dock. The HUD groups city stats and save status, and the scrollable construction tray highlights the selected tool and road type.
- Refreshed the four-step city guide with direct road and residential tool buttons, progress based on city updates, and paused-growth guidance. Replay resets the guide in the active city slot.
- Added repository contributor/agent guidance, a CitySimulator-specific skill, a skill/tooling inventory, and an architecture overview.
- Corrected the README's current ownership/save description and identified historical phase notes that require caveats.
- Added a shared `ReleaseConfig.VERSION` value, shown in Settings and recorded additively in save metadata.
- Added fail-closed Roblox text filtering for player-authored city, district, and bus-route names, including names loaded from existing saves. Filtered names are validated before mutation; limits count UTF-8 characters and save validation truncates without splitting Unicode characters.
- Preserved the host-only city rename and existing district-create guest-build permission gate.
- Raised UI controls and close buttons across management panels (`Budget`, `Economy`, `Analytics`, `Stats`, `Infra`, `Traffic`, `Help`, `Settings`, `Milestones`, `EventCenter`) to `>= 44×44` px minimum touch targets; added 0.3s touch hold-reveal tooltips and empty/loading panel states.
- Enabled two-finger touch camera panning during active tool placement while keeping single-finger drag for placement; added explicit Gamepad support disclosure in Settings and `PUBLISHING.md`.
- Switched overlays to colorblind-safe palettes (`Theme.Colors.overlayLow`/`Mid`/`High`/`Alert`), suppressed value flashes under reduced motion, and replaced terse `"Failed"`/`"Delete failed"` copy with plain language.
- Improved presentation performance: squared-distance culling & tag caching in `EnvironmentController`, cached pedestrian heads & 20 Hz Low-tier rate in `CitizenPresentationService`, vehicle `Model` pooling & quality caps in `TrafficSimulationService` + `VehicleVisualKit`, and hoisted/tier-capped `StreetFurnitureService`. Added Studio-only `StudioPerfHarness` (`RunService:IsStudio()`, never saved) and MicroProfiler capture table (`Not run`).
- Extended `FacadeStyle` / `BuildingVisualFactory` with deterministic 1×1 LOD budgets (`BUILDING_VARIANTS.md`, default OFF `ENABLE_FACADE_STYLES = false`) and added Inspect Overview/Details tabs + desktop vertical views rail behind `ENABLE_HUD_LAYOUT = false`.
- Added Studio-gated `Log.luau`, removed dead `LegacyToolHosts`, added default-OFF `ReleaseAnalytics.luau` (`ENABLE_ANALYTICS = false`, zero personal/save data), and displayed read-only `ReleaseConfig.VERSION` in Settings and Credits.

## Release status

This project is not approved for public launch. See `PUBLISHING.md`, `TEST_PLAN.md`, and `release/LISTING.md` for blockers and Studio evidence still required (all Studio/device/DataStore/MicroProfiler checks remain **Not run**).


### v1.1 ideas

Scenarios, leaderboards, and additional progression systems are deferred until the core first-city experience has been playtested.
