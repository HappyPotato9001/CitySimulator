# CitySimulator Non-Save Polish Progress Log (Prompt B)

> Base branch: `polish/prompt-b-non-save` created from Prompt A final commit `22ff4fc` (`PROMPT A COMPLETE`, final code/docs commit `b21319a`).
> Working tree verified clean (no uncommitted save/slot/migration changes).

## Queue

### Stage 1: UI tokens and components
- [x] 1.1 List every hard-coded size, color, radius, and font in the UI files (no changes yet).
- [x] 1.2 Add missing tokens to `Theme.luau`: spacing, type scale, radii, strokes, elevation, color roles (surface, surface-raised, accent, positive, warning, danger, text primary/secondary/disabled), animation timings.
- [x] 1.3 Replace magic numbers with tokens, one file per commit.
- [x] 1.4 `Components.luau`: consistent idle/hover/pressed/disabled/selected states for buttons, toggles, tabs, and list rows; tween timing from tokens.
- [x] 1.5 Tooltips (name, cost, description) with a tap alternative for touch.
- [x] 1.6 Empty and loading states per panel.
- [x] 1.7 Every button works or is hidden; list any that do nothing.

### Stage 2: Touch and accessibility
- [x] 2.1 Fix every touch target under 44x44 px.
- [x] 2.2 Check safe areas and UIScale for phone, tablet, and desktop; fix overlaps.
- [x] 2.3 Honor reduced motion everywhere; remove flashing.
- [x] 2.4 Colorblind-safe overlay palettes; remove red/green-only distinctions.
- [x] 2.5 Replace raw error strings and internal names shown to players with plain language.
- [x] 2.6 Gamepad: report what works; mark unsupported items clearly in Settings and `PUBLISHING.md`.
- [x] 2.7 Touch camera: pinch zoom, two-finger pan, no conflict with tap-to-place, clear confirm/cancel for placement and road drawing.

### Stage 3: Performance (presentation only)
- [x] 3.1 Estimate Parts and instances per unit (building by type/level, road cell, furniture, vehicle, pedestrian) and totals at small, medium, large.
- [x] 3.2 Find hot loops that scale with city size instead of what is on screen.
- [x] 3.3 Distance culling and LOD for window glow, furniture, props, pedestrians, vehicle detail, driven by camera distance and quality tier.
- [x] 3.4 Dirty flags instead of all-city loops.
- [x] 3.5 Pooling and per-tier caps for vehicles, pedestrians, particles.
- [x] 3.6 Fix client and visual leaks (connections, instances, tables).
- [ ] 3.7 BLOCKED (save schema default) — `SaveValidator.luau` / `SaveDataService.luau` are FORBIDDEN. Note: `SaveValidator.luau:71` already defaults `visualQuality` to `2` (**Medium**, verified read-only), and each tier (`1/2/3`) now measurably scales presentation load; switching mobile saves to default `1` (Low) server-side is BLOCKED.
- [x] 3.8 Studio-only counters (`RunService:IsStudio()`) and an in-memory synthetic city generator (never saved).
- [x] 3.9 Write an exact MicroProfiler procedure and results table (all `"Not run"`).

### Stage 4: First 10 minutes (config and client only)
- [x] 4.1 Estimate seconds to first road, zone, utilities, building, and first 100 population from real config.
- [x] 4.2 Tuned values so the first building appears in about 60-90 seconds of correct play; table of old, new, reason; config only.
- [x] 4.3 Tutorial that advances only on real world state (read existing state; do not add remotes).
- [x] 4.4 "What should I do next?" hint from existing demand factors with a jump-to button, computed client-side from existing snapshot.
- [x] 4.5 Plain-language rejection messages with a marker on the blocking cell, mapping existing server reasons.
- [x] 4.6 Broke-with-no-income: text explanation pointing to existing refund/bulldoze options only (any new money source is BLOCKED).
- [x] 4.7 Placement ghost valid/invalid, build-in effect, milestone toasts, SoundManager slots (empty, silent-safe), volume sliders.
- [x] 4.8 Gentle or off early disasters via config; goals always visible.
- [x] 4.9 Observer sheet for watching a new player on a phone.

### Stage 5: Visual variants and original UI (flags default OFF)
- [x] 5.1 Variants for existing single-cell buildings derived ONLY from existing `styleSeed`, zone, level, and district theme (`BUILDING_VARIANTS.md`, append-only seed mapping, Part budgets, Low/Medium/High LOD, flag OFF reproduces today's look exactly).
- [x] 5.2 Original UI on `Theme` and `Components` tokens behind `ReleaseConfig.ENABLE_HUD_LAYOUT = false` + `UI_STYLE_GUIDE.md`.
- [x] 5.3 Tests: seed determinism, Part budgets, variant/base equivalence, old-look-unchanged.

### Stage 6: Release hygiene (non-save)
- [x] 6.1 Remove or gate debug code with `RunService:IsStudio()`.
- [x] 6.2 Add a `Log` module with levels; remove per-tick prints. *(Partial — `EconomyService.luau` and `SaveDataService.luau` are BLOCKED by Prompt B's FORBIDDEN list; all permitted noisy/debug services updated.)*
- [x] 6.3 Remove dead code and `LegacyToolHosts` only if nothing depends on it.
- [x] 6.4 `AnalyticsService` events (no personal data, no save events): tutorial completion, first road/zone/building, first 100 pop, session length, errors, version tag.
- [x] 6.5 `ReleaseConfig` kill-switches for every risky feature, safest default.
- [x] 6.6 `VERSION` shown in Settings and Credits (read-only; do not touch save metadata).

### Stage 7: Documentation and final report
- [x] 7.1 Update `README.md`, `CONTRIBUTING.md`, `AGENTS.md`, `SKILLS_LOG.md`, `ASSETS_NEEDED.md`, `PUBLISHING.md`, `RELEASE_NOTES.md`, `TEST_PLAN.md`, `QUALITY_SCORECARD.md`.
- [x] 7.2 Store-page copy with original title, icon & thumbnail art briefs, trailer storyboard (no fake asset IDs).
- [x] 7.3 Release test matrix (test, platform, expected, Passed/Failed/Not run).
- [x] 7.4 FINAL REPORT (Prompt B).

---

## Observed Results & Step Notes

### Precondition
- `PROGRESS.md` verified containing `PROMPT A COMPLETE (final code/docs commit: b21319a, branch safety/tower-pilot-v5)`.
- Branch `polish/prompt-b-non-save` created directly from Prompt A final commit `22ff4fc`. Working tree verified clean.

### Stages 1–2: UI Tokens, Components, Touch & Accessibility
- **1.1–1.3 Tokens (`1d9dd94`, `a89cadc`, `5019f45`, `cbc9939`, `0b704f3`)**: Audited hard-coded UI RGB/Font/Radius values (noting 4 intentional weather/glow RGB constants in `EnvironmentController.luau` are lighting, not UI); added `scrim`, `overlayLow`/`overlayMid`/`overlayHigh`/`overlayAlert`, `tool*`, and `zoneTint` tokens to `Theme.luau`; replaced magic values across `init.client.luau`, `ConstructionDock.luau`, `PlacementController.luau`, and `UIController.luau` one file per commit.
- **1.4–1.7 Components & Panel States (`69a5176`, `1e487bc`)**: Verified `Components.luau` hover/press/selected/disabled states + `Theme.getTween`; added 0.3s touch hold-reveal (`2.5s` auto-hide) to `Components.tooltip`; added empty-state labels to `analyticsChart` and `eventCenterList`; audited all buttons (all active buttons have `Activated`/`MouseButton1Click` handlers; `LegacyToolHosts` is hidden `Visible = false` and slated for Stage 6.3 cleanup).
- **2.1–2.6 Touch Targets, Safe Areas, Motion, Palettes, Copy & Gamepad (`69a5176`, `1e487bc`, `f0dbb03`)**:
  - Raised `windowTitle` close (`44x44`) and all sub-44px controls across `UIController` (`Focus`, `Dismiss`, `Claim`, `Spec*`, `AutoTrade`, tax boxes/`Apply`, `Fund*`, `metricRow`, `OvP`/`OvW`/`OvS`, `OvT`/`ClearDraft`, `Mute`, panel `Close` buttons) to `>= 44` px (`Theme.Target.minTouch`).
  - Confirmed all `ScreenGui`s (`Error`, `CityTitleMenu`, `CityHUD`, `GameplayModes`) set `Enum.ScreenInsets.CoreUISafeInsets` and `Components.responsiveScale` clamps `UIScale` (`1.0` on touch, `0.85–1.0` on desktop).
  - Updated `flashLabel` to return early when `localSettings.reducedMotion` is enabled.
  - Replaced red/green-only overlays (`landValueColor`, `occupancyColor`, Crime, Density, Happiness, Pollution, Slope, service coverages) with colorblind-safe Okabe-Ito-inspired `overlayLow`/`overlayMid`/`overlayHigh`/`overlayAlert` tokens and updated legend labels.
  - Replaced `"Failed"` / `"Budget update failed"` / `"Weather failed"` / `"Delete failed"` copy with plain language.
  - Added read-only `GamepadInfo` section in Settings (menu focus navigation & right-stick camera work; virtual-cursor grid placement/road drag/terrain sculpt unsupported). Will mirror in `PUBLISHING.md` in Stage 7.1.
- **2.7 Touch Camera (`ae72e4d`)**: Updated `CameraController.luau` `TouchPan` so two-finger pan (`#positions == 2`) stays enabled during tool placement while one-finger pan (`#positions == 1`) yields to single-finger placement drag and the `Confirm`/`Cancel` touch draft bar.
- **Verification (commits `1e487bc`, `ae72e4d`, `f0dbb03`)**:
  - `rojo build default.project.json -o CitySimulator.rbxlx` → exit 0 (`Built project to CitySimulator.rbxlx`)
  - `.tools/stylua.exe --check src tests` → exit 0
  - `.tools/selene.exe src/client/Controllers/UIController.luau` / `CameraController.luau` / `TitleMenuController.luau` → 0 errors, 0 parse errors (pre-existing style warnings only)
  - All 8 Lune suites (`FacadeStyle.test.luau`: 90 passed, `FirstCityRules.test.luau`: passed, `InteriorRules.test.luau`: 25 passed, `LargeBuildingRules.test.luau`: 14 passed, `SaveValidator.test.luau`: 23 passed, `SlotDeletionCore.test.luau`: 17 passed, `SlotMigrationCore.test.luau`: 27 passed, `SlotStorageCore.test.luau`: 28 passed) → exit 0.
  - Live Studio / mobile touch & gamepad checks → `Not run` (requires Roblox Studio).

### Stage 3: Performance (Presentation Only)
- **3.1 Unit & City Totals (from code in `BuildingVisualFactory.luau`, `RoadService.luau`, `StreetFurnitureService.luau`, `CitizenPresentationService.luau`, `VehicleVisualKit.luau`)**:
  - **1×1 Building**: L1 House `~13–17 Parts`; L2 Shop/Home `~16–22 Parts`; L3 Mid-rise `~32–44 Parts`; L4–L5 High-rise `~50–115 Parts` (average mixed city `~25–36 Parts`). **2×2 Office Tower**: `~40–65 Parts` + interior prompts.
  - **Road cell**: `1–4 Parts` (`~2.2` avg: base road + optional straight marking/curbs).
  - **Street furniture**: Sidewalks `0–4 SW Parts/road`, Crosswalks `4 XW Parts/intersection`, Lamp `2 Parts` (cap `120`), Tree `2 Parts` (cap `180`), Bench `1 Part` (cap `60`).
  - **Vehicle**: Car `10 Parts`, Van/Emergency `11 Parts`, Truck/Bus `13 Parts` (cap `80` active).
  - **Pedestrian**: `2 Parts` (`Ped` + `Head`; tier cap `15/40/55`).
  - **City totals**: **Small** (40 roads, 30 bldgs L1–2, 15 veh, 15 peds) ≈ `~870 Parts (~1,000 Inst)`; **Medium** (150 roads, 120 bldgs L1–4, 45 veh, 40 peds) ≈ `~4,940 Parts (~5,800 Inst)`; **Large** (350 roads, 350 bldgs L1–5 + tower, 80 veh, 55 peds) ≈ `~15,180 Parts (~17,500 Inst)`.
- **3.2–3.6 Hot Loops, Culling/LOD, Dirty Flags, Pooling & Leak Fixes (`4994285`, `0db562e`, `39a3d91`, `7c72456`, `0bade91`, `ce8d682`)**:
  - `EnvironmentController.luau` (`4994285`): Cached `CollectionService` tag lists instead of calling `GetTagged` on every `0.35s` pass; skipped `CityWindowGlow` iteration completely when Low-tier budget is `0` (saves up to `~8,000` window inspections per pass at Low quality); switched `.Magnitude` to squared-distance comparison; disabled `Rain` `ParticleEmitter` when rate `<= 0`; tracked connections and pruned unparented parts from `lit`.
  - `CitizenPresentationService.luau` (`0db562e`): Cached `PedRecord.head` (eliminates up to `~6,600` `FindFirstChild("Head")` tree scans/sec); added `destDirty` 2s cache for `collectDestinations()` instead of scanning every building + road on every pedestrian hop; throttled Low-tier movement loop to `20 Hz` (`66%` fewer CFrame updates on Low).
  - `VehicleVisualKit.luau` (`39a3d91`) + `TrafficSimulationService.luau` (`7c72456`): Added `Model` pooling per vehicle category (eliminating `Instance.new`/`Destroy` churn per trip), wired quality-tier visual caps (`30 / 60 / 80`, saving up to `62.5%` active vehicle Models at Low tier), added `VehicleVisualKit.setLowDetail` + `layoutAnchored(..., lowDetail)` to skip `Wheel`/`Bumper` child updates (`~6–8` CFrame writes/vehicle saved per `0.1s` tick on Low), and cleared pools on `shutdown()`.
  - `StreetFurnitureService.luau` (`0bade91`): Hoisted `RoadNetworkService`/`DistrictService` `require`s out of the per-road loop and added `setQuality` tier caps (Low `40/50/0` lights/trees/benches & 2 crosswalk stripes vs Med `120/180/60` vs High `160/240/80`).
  - `src/server/init.server.luau` (`ce8d682`): Wired `SetPlayerSettings` `visualQuality` propagation to `TrafficSimulationService`, `StreetFurnitureService`, and `CitizenPresentationService`.
- **3.7 Quality Default (BLOCKED on SaveValidator/SaveDataService)**:
  - Observed read-only that `SaveValidator.luau:71` defaults `visualQuality` to `2` (Medium). Changing or persisting a different mobile default inside `SaveValidator.luau`/`SaveDataService.luau` is **BLOCKED** by Prompt B scope rules.
- **3.8–3.9 Studio Counters, Synthetic City & MicroProfiler (`b84b291`, `TEST_PLAN.md`)**:
  - Added `src/server/Services/StudioPerfHarness.luau` gated strictly by `RunService:IsStudio()` (live Part/Instance/active-unit counters + in-memory `small`/`medium`/`large` synthetic visual generator under `_SyntheticPerfPreview`, never saved).
  - Updated `TEST_PLAN.md` (`PERF-1/2/3`) with exact `StudioPerfHarness` + MicroProfiler capture steps and Low/Med/High comparison table (all `"Not run"`).
  - Verification on latest code (`b84b291`): `rojo build` exit 0, `stylua --check src tests` exit 0, `selene` 0 errors, all 8 Lune suites exit 0. MicroProfiler captures → `Not run`.

### Stage 4: First 10 Minutes (Verified Config, Client & Rules)
- **4.1–4.2 Config & Timing Verification (`Config.luau`, `ProgressionConfig.luau`, `ServiceConfig.luau`, `FIRST_CITY.md`)**:
  - `Config.STARTING_MONEY = 100_000`, `SIM_TICK_INTERVAL = 5`, `GROW_BASE_CHANCE = 0.35`, `FIRST_HOME_MIN_DEMAND = 25` (guaranteed first-home roll via `FirstCityRules.firstHome` within 1 tick = `5s` once demand `>= 25`), `BULLDOZE_ROAD_REFUND_PERCENT = 0.25`.
  - Tuned parameters verified in config & `FIRST_CITY.md`:
    | Setting | Old | New | Reason |
    |---|---|---|---|
    | `FirstCityRules.firstHome` | `0.35 × demand/100` roll per lot | Guaranteed eligible roll at 0 homes & demand `>= 25` | Eliminate 36s+ RNG wait after zoning |
    | `ServiceConfig.EARLY_DISASTER_GRACE_DAYS` | `0` (immediate rolls) | `120` simulated days (`600s` @ 1x) | Protect utility setup before disasters |
    | `ProgressionConfig` `growing_neighborhood` | `50` residents | `25` residents | Reachable early milestone (reward `$2,000` unchanged) |
    | `FirstCityRules.advice` congestion threshold | None | `70/100` | Suggest road upgrade under heavy traffic |
    | `Feedback.masterVolume` | Fixed gain | `0.80` default + Settings `FeedbackVolume` slider (`0–100%`) | Adjustable audio while `FeedbackSounds` 5 slots stay `""` silent-safe |
- **4.3–4.9 Rules, Client UX, Audio & Observer Sheet**:
  - `FirstCityRules.step` advances `0..5` strictly on real state (`roads`, `zones`, `homes`, `power`, `water`); `FirstCityRules.advice` drives the `"Next move"` advisor & tool jump button (`UIController.luau:616-657`).
  - `PlacementController.luau` highlights blocked tiles (`blockedX`/`blockedZ`) and maps rejections via `FirstCityRules.placementMessage`.
  - Broke-with-no-income recovery (`UIController.luau:638`) directs players only to existing **Undo** or **Demolish (`Bulldozer`)** 25% road refunds (zero new money sources; any new grant is BLOCKED).
  - `FeedbackSounds.luau` defines 5 empty silent-safe slots (`click`, `place`, `bulldoze`, `milestone`, `alert`); `FIRST_CITY_OBSERVER.md` documents the phone uncoached-player observation sheet; `tests/FirstCityRules.test.luau` passed (exit 0). Studio walkthroughs → `Not run`.

### Stage 5: Visual Variants & Flag-Gated UI (`3c7c426`..`4e32031`)
- **5.1 Single-Cell Variants & LOD (`372dc48`, `a33e4b3`, `fb61e61`)**:
  - Extended `src/shared/FacadeStyle.luau` with `BUDGETS`, `partBudget(level, lod)`, and `describe(enabled, seed, zone, level, districtTheme, lod)` (returns `nil` when `enabled == false`).
  - Wired `BuildingVisualFactory.build` behind `ReleaseConfig.ENABLE_FACADE_STYLES = false` with Low-LOD window/trim capping and `FacadeBucket` traceability while keeping `ENABLE_FACADE_STYLES = false` identical to the prior baseline and leaving `buildOfficeTower` untouched.
  - Added `BUILDING_VARIANTS.md` documenting append-only seed buckets (`1..6`), finishes, and Low (`12..34` Parts) / Medium / High (`18..118` Parts) budgets.
- **5.2 Flag-Gated HUD Layout (`3c7c426`, `80ac89e`, `8c038df`)**:
  - Added `ENABLE_HUD_LAYOUT = false` in `ReleaseConfig.luau` (preserving all existing default-OFF flags).
  - Implemented `Overview`/`Details` tabs on Inspect and a desktop (`>= 800×440`) vertical left-rail Map Views bar in `UIController.luau` behind `ReleaseConfig.ENABLE_HUD_LAYOUT`; updated `UI_STYLE_GUIDE.md`.
- **5.3 Pure-Logic Tests (`4e32031`)**:
  - Expanded `tests/FacadeStyle.test.luau`: `90` fixed seed mappings, `ENABLE_FACADE_STYLES == false` baseline `nil` check, monotonic Low/Med/High LOD Part budgets, and functional equivalence.
  - Verification (`4e32031`): `rojo build` exit 0, `stylua --check src tests` exit 0, `selene` 0 errors, `luau-analyze` (on `FacadeStyle.luau` + `tests/FacadeStyle.test.luau`) 0 errors, all 8 Lune suites exit 0. Visual Studio review → `Not run`.

### Stage 6: Release Hygiene (`384fb7c`..`6fcede9`)
- **6.1–6.2 Logging & Studio Gating (`384fb7c`, `80a2a81`, `367d720`, `c6b8b85`, `6fcede9`)**:
  - Created `src/shared/Log.luau` (`debug`/`info` gated on `RunService:IsStudio()`, `warn`/`error` active).
  - Replaced debug/periodic/verbose prints in `TrafficSimulationService.luau`, `StreetFurnitureService.luau`, `SimulationService.luau`, and `src/server/init.server.luau` with `Log.debug`; confirmed `StudioPerfHarness.luau` is strictly `RunService:IsStudio()` gated.
  - **BLOCKED**: `EconomyService.luau` and `SaveDataService.luau` print calls left untouched because editing either file is FORBIDDEN by Prompt B rules.
- **6.3 Dead Code (`cc838be`)**:
  - Verified zero external or active UI references to `LegacyToolHosts` (`legacyTools`, `toolButtons`, and 7 hidden legacy toolbars) and removed 334 lines cleanly from `UIController.luau`.
- **6.4 Analytics (`6fcede9`)**:
  - Added `src/server/Services/ReleaseAnalytics.luau` behind `ReleaseConfig.ENABLE_ANALYTICS = false`. Records no personal or save data; stamps `ReleaseConfig.VERSION`; hooks `SessionSeconds`, `FirstRoad`, `FirstZone`, `FirstBuilding`, `Pop100`, `TutorialComplete`, and `ServerError` in permitted non-save server code (`init.server.luau`, `SimulationService.luau`).
- **6.5–6.6 Kill-Switches & Version (`3c7c426`, `b8d2b47`)**:
  - Confirmed all `ReleaseConfig.luau` flags (`ENABLE_ANALYTICS`, `ENABLE_MONETIZATION`, `ENABLE_EXTERNAL_ASSET_LOADING`, `ENABLE_LARGE_BUILDINGS`, `ENABLE_FACADE_STYLES`, `ENABLE_TOWER_INTERIORS`, `ENABLE_HUD_LAYOUT`) default to `false`.
  - Confirmed `ReleaseConfig.VERSION` (`"0.2.0"`) renders read-only in Settings (`UIController.luau`) and Credits (`TitleMenuController.luau`).
  - Verification (`6fcede9`): `rojo build` exit 0, `stylua --check src tests` exit 0, `selene` 0 errors, all 8 Lune suites exit 0. Studio telemetry/credits checks → `Not run`.

### Stage 7: Documentation & Final Verification (`687d20d`, `e9c123b`)
- **7.1 Repository Docs (`687d20d`)**: Updated `README.md`, `CONTRIBUTING.md`, `AGENTS.md`, `SKILLS_LOG.md`, `ASSETS_NEEDED.md`, `PUBLISHING.md` (including explicit Gamepad support section & updated privacy/analytics disclosure), `RELEASE_NOTES.md`, `TEST_PLAN.md` (`e79564c`), and `QUALITY_SCORECARD.md`.
- **7.2–7.3 Listing, Art Briefs, Storyboard & Matrix (`e9c123b`)**: Updated `release/LISTING.md` (`City Foundry` tagline & description, square 512×512 icon brief, 1920×1080 thumbnail brief, 30s trailer storyboard with 0 fake asset IDs, and full Release Test Matrix).
- **7.4 Final Verification Sweep (on `e9c123b`)**:
  - `git diff --check` → exit 0
  - `rojo build default.project.json -o CitySimulator.rbxlx` → exit 0 (`Built project to CitySimulator.rbxlx`)
  - `.tools/stylua.exe --check src tests` → exit 0
  - `.tools/selene.exe src` → 0 errors, 126 warnings, 0 parse errors
  - `.tools/luau-analyze.exe` on pure non-Roblox shared modules (`ReleaseConfig`, `FacadeStyle`, `FirstCityRules`, `InteriorRules`, `LargeBuildingRules`, `SlotDataIntegrity`, `SlotDeletionCore`, `SlotMigrationCore`, `SlotStorageCore`) + `FacadeStyle.test.luau` + `FirstCityRules.test.luau` → exit 0
  - All 8 Lune suites (`tests/*.test.luau`) → exit 0 (`FacadeStyle`, `FirstCityRules`, `InteriorRules`: 25, `LargeBuildingRules`: 14, `SaveValidator`: 23, `SlotDeletionCore`: 17, `SlotMigrationCore`: 27, `SlotStorageCore`: 28)
  - All Studio / real-device / gamepad / DataStore / MicroProfiler / observer checks → `Not run`
  - **Blocked items (FORBIDDEN by Prompt B)**: Stage 3.7 server-side mobile `visualQuality` save default (`SaveValidator.luau`/`SaveDataService.luau`; already defaults `2` Medium), Stage 4.6 any new money grant for broke-with-no-income without assets (`EconomyService.luau`), and Stage 6.2 replacing verbose/transaction prints inside `EconomyService.luau` and `SaveDataService.luau`.

PROMPT B COMPLETE (final code/docs commit: `e9c123b`, branch `polish/prompt-b-non-save`, base `22ff4fc`).
