# CitySimulator Non-Save Polish Progress Log (Prompt B)

> Base branch: `polish/prompt-b-non-save` created from Prompt A final commit `22ff4fc` (`PROMPT A COMPLETE`, final code/docs commit `b21319a`).
> Working tree verified clean (no uncommitted save/slot/migration changes).

## Queue

### Stage 1: UI tokens and components
- [ ] 1.1 List every hard-coded size, color, radius, and font in the UI files (no changes yet).
- [ ] 1.2 Add missing tokens to `Theme.luau`: spacing, type scale, radii, strokes, elevation, color roles (surface, surface-raised, accent, positive, warning, danger, text primary/secondary/disabled), animation timings.
- [ ] 1.3 Replace magic numbers with tokens, one file per commit.
- [ ] 1.4 `Components.luau`: consistent idle/hover/pressed/disabled/selected states for buttons, toggles, tabs, and list rows; tween timing from tokens.
- [ ] 1.5 Tooltips (name, cost, description) with a tap alternative for touch.
- [ ] 1.6 Empty and loading states per panel.
- [ ] 1.7 Every button works or is hidden; list any that do nothing.

### Stage 2: Touch and accessibility
- [ ] 2.1 Fix every touch target under 44x44 px.
- [ ] 2.2 Check safe areas and UIScale for phone, tablet, and desktop; fix overlaps.
- [ ] 2.3 Honor reduced motion everywhere; remove flashing.
- [ ] 2.4 Colorblind-safe overlay palettes; remove red/green-only distinctions.
- [ ] 2.5 Replace raw error strings and internal names shown to players with plain language.
- [ ] 2.6 Gamepad: report what works; mark unsupported items clearly in Settings and `PUBLISHING.md`.
- [ ] 2.7 Touch camera: pinch zoom, two-finger pan, no conflict with tap-to-place, clear confirm/cancel for placement and road drawing.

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
