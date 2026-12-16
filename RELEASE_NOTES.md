# Release notes

## Unreleased — `1.0.0` release candidate (private-test ready)

### Persistence, slots, migration, and Phase 18 systems
- Implemented three personal city save slots (`CitySimulator_City_v1 / u_<UserId>_s<1..3>`), lightweight slot index (`CitySimulator_SlotIndex_v1`), per-slot session leases (`CitySimulator_Lock_v1`), typed-name soft delete with verified >=30-day recovery backups, and retry-safe legacy `u_<UserId>` → slot 1 migration with retained staging copies (legacy key remains read-only and never overwritten).
- Added the optional 2×2 Commercial office tower pilot (`ENABLE_LARGE_BUILDINGS = false` by default) with lazy schema **v5** saves (ordinary cities stay on **v4**; flag-OFF builds fail closed without overwriting tower saves).
- Added bounded, server-validated enterable single-cell residential and commercial interiors (`InteriorService` / `InteriorRoom` / `InteriorController`), persistent `Exit` control, demolition/host-leave evacuation, and optional tower lobby/floor-2 interiors behind `ENABLE_TOWER_INTERIORS = false`.
- Shared `ReleaseConfig.VERSION` is `"1.0.0"`, shown in Settings and Title Menu Credits and recorded additively in save metadata and slot summaries.

### Security, stability, and RC closeout hardening
- Hardened all 69 remotes (58 `RemoteFunction`s + 11 `RemoteEvent`s): recursive payload validation, owner-only default-deny, centralized `worldGate` (`SimulationService.isWorldReady()`) on all mutating remotes outside the pre-ready allowlist, `SetSimSpeed` session-ended and world-readiness guards, and a 10-second per-player cooldown on `RequestManualSave`.
- Added fail-closed Roblox `TextService` filtering for player-authored city, district, and bus-route names, including names loaded from existing saves, with UTF-8-safe length limits.
- Added first-run mobile default Visual Quality Low (`1`) for brand-new cities on touch-only devices without changing any existing player's saved quality or bumping schema (`FirstCityRules.resolveInitialVisualQuality`, verified in Lune).
- Routed verbose `EconomyService` and `SaveDataService` diagnostic prints through Studio-gated `Log.debug` with zero logic changes.
- Documented three server-authoritative broke-with-no-income recovery options in `ECONOMY_RECOVERY_PROPOSAL.md` (awaiting design selection; no economy balance change implemented).

### UI, touch, accessibility, and presentation performance
- Added responsive safe-area HUD layouts, scrollable compact menus, `>= 44×44` px minimum touch targets across management panels, 0.3s touch hold-reveal tooltips, two-finger touch camera panning during tool placement, and explicit partial-Gamepad disclosure in Settings and `PUBLISHING.md`.
- Refreshed the four-step city guide with world-state verification and paused-growth guidance; switched overlays to colorblind-safe palettes; suppressed value flashes under reduced motion; replaced terse errors with plain language.
- Improved presentation performance with squared-distance window culling, cached pedestrian heads and 20 Hz Low-tier updates, vehicle `Model` pooling and quality-tier caps, hoisted/tier-capped street furniture, Studio-only `StudioPerfHarness` (`RunService:IsStudio()`, never saved), default-OFF `FacadeStyle` 1×1 LOD budgets (`ENABLE_FACADE_STYLES = false`), and default-OFF Inspect/views rail layout (`ENABLE_HUD_LAYOUT = false`).
- Removed dead `LegacyToolHosts` and added default-OFF `ReleaseAnalytics.luau` (`ENABLE_ANALYTICS = false`, zero personal or save data).

## Release status

**Approved for private test publish; No-Go for public launch until manual Studio checks pass.** Source `1.0.0` keeps production kill-switches off, public lobby on, and silent licensed-asset fallbacks. Run `pwsh -File release/Test-Release.ps1`, upload `CitySimulator.rbxlx` to a **private** test experience, then complete the ordered Studio matrix in `TEST_PLAN.md` before opening public access. See `PUBLISHING.md`, `QUALITY_SCORECARD.md`, and `release/LISTING.md`.

### v1.1 ideas

Scenarios, leaderboards, virtual-cursor Gamepad grid placement, and additional progression systems are deferred until the core first-city experience has been playtested.

### Low-risk reading and control polish

- Construction tray Help gives touch players a direct way to read tool details.
- Wrapped toast text can grow with its content. The treasury balance no longer flashes.
- Deferred v1.1 idea: optional larger HUD text and high-contrast overlay labels.

## Building remake pilot

Added default-off architectural details for zoned, civic and tourism buildings and a factory office entry path. Studio checks are pending.

## Single-cell entrance pilot

ENABLE_PILOT_ENTRANCES defaults off. The pilot reuses existing Parts and materials for residential, shop and office entrances. Studio appearance, frame time and entry checks are Not run. See WALKIN_BUILDINGS_DESIGN.md for the scale decision.
