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
- [ ] 3.1 Estimate Parts and instances per unit (building by type/level, road cell, furniture, vehicle, pedestrian) and totals at small, medium, large.
- [ ] 3.2 Find hot loops that scale with city size instead of what is on screen.
- [ ] 3.3 Distance culling and LOD for window glow, furniture, props, pedestrians, vehicle detail, driven by camera distance and quality tier.
- [ ] 3.4 Dirty flags instead of all-city loops.
- [ ] 3.5 Pooling and per-tier caps for vehicles, pedestrians, particles.
- [ ] 3.6 Fix client and visual leaks (connections, instances, tables).
- [ ] 3.7 New mobile players default to Low or Medium; the setting persists; each tier measurably reduces work.
- [ ] 3.8 Studio-only counters (`RunService:IsStudio()`) and an in-memory synthetic city generator (never saved).
- [ ] 3.9 Write an exact MicroProfiler procedure and results table (all `"Not run"`).

### Stage 4: First 10 minutes (config and client only)
- [ ] 4.1 Estimate seconds to first road, zone, utilities, building, and first 100 population from real config.
- [ ] 4.2 Tuned values so the first building appears in about 60-90 seconds of correct play; table of old, new, reason; config only.
- [ ] 4.3 Tutorial that advances only on real world state (read existing state; do not add remotes).
- [ ] 4.4 "What should I do next?" hint from existing demand factors with a jump-to button, computed client-side from existing snapshot.
- [ ] 4.5 Plain-language rejection messages with a marker on the blocking cell, mapping existing server reasons.
- [ ] 4.6 Broke-with-no-income: text explanation pointing to existing refund/bulldoze options only (any new money source is BLOCKED).
- [ ] 4.7 Placement ghost valid/invalid, build-in effect, milestone toasts, SoundManager slots (empty, silent-safe), volume sliders.
- [ ] 4.8 Gentle or off early disasters via config; goals always visible.
- [ ] 4.9 Observer sheet for watching a new player on a phone.

### Stage 5: Visual variants and original UI (flags default OFF)
- [ ] 5.1 Variants for existing single-cell buildings derived ONLY from existing `styleSeed`, zone, level, and district theme (`BUILDING_VARIANTS.md`, append-only seed mapping, Part budgets, Low/Medium/High LOD, flag OFF reproduces today's look exactly).
- [ ] 5.2 Original UI on `Theme` and `Components` tokens behind `ReleaseConfig.ENABLE_HUD_LAYOUT = false` + `UI_STYLE_GUIDE.md`.
- [ ] 5.3 Tests: seed determinism, Part budgets, variant/base equivalence, old-look-unchanged.

### Stage 6: Release hygiene (non-save)
- [ ] 6.1 Remove or gate debug code with `RunService:IsStudio()`.
- [ ] 6.2 Add a `Log` module with levels; remove per-tick prints.
- [ ] 6.3 Remove dead code and `LegacyToolHosts` only if nothing depends on it.
- [ ] 6.4 `AnalyticsService` events (no personal data, no save events): tutorial completion, first road/zone/building, first 100 pop, session length, errors, version tag.
- [ ] 6.5 `ReleaseConfig` kill-switches for every risky feature, safest default.
- [ ] 6.6 `VERSION` shown in Settings and Credits (read-only; do not touch save metadata).

### Stage 7: Documentation and final report
- [ ] 7.1 Update `README.md`, `CONTRIBUTING.md`, `AGENTS.md`, `SKILLS_LOG.md`, `ASSETS_NEEDED.md`, `PUBLISHING.md`, `RELEASE_NOTES.md`, `TEST_PLAN.md`, `QUALITY_SCORECARD.md`.
- [ ] 7.2 Store-page copy with original title, icon & thumbnail art briefs, trailer storyboard (no fake asset IDs).
- [ ] 7.3 Release test matrix (test, platform, expected, Passed/Failed/Not run).
- [ ] 7.4 FINAL REPORT (Prompt B).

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
