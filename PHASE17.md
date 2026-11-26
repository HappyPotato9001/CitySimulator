# Phase 17 — Stability, Safety, and Release Assessment

## Release decision

**No-go for public release.** The current Rojo project builds, and this phase adds stricter guest permissions plus a DataStore payload-size guard. The requested per-player slot menu, private/visiting-city flow, performance LOD, and Roblox Studio evidence are still missing. Use the checklist below in a separate published test experience before opening the experience publicly.

## Phase A audit summary

The source review covered `README.md`, `PUBLISHING.md`, `PHASE10.md`–`PHASE16.md`, server/client source, remotes, save validation, and the generated UI review files. Roblox Studio runtime, cloud DataStores, multiplayer, device emulation, and profiling were **not run**.

| Severity | Finding | Current status |
|---|---|---|
| Critical | Save lock refresh previously ignored the returned lock token; a stale server could write after losing the lease. | Patched in commit `8898e90`: refresh must return the matching token; uncertain ownership aborts saves and freezes the city. Studio lock contention remains unverified. |
| Critical | Host leave evaluated `PlayableVehicleService.releasePlayer` without requiring the service. | Patched in `8898e90`; verified by source/build only. The in-progress host-leave path now ends the session instead of promoting a guest. |
| High | Guests could mutate the host’s shared city without the host opting in. | Patched in `7d52689`: guest mutations are denied by default; host can enable construction. Host-only economy, tutorial, save, settings, and undo/redo actions remain gated. Studio multiplayer verification remains outstanding. |
| High | City saves could exceed Roblox’s per-key limit although entity count limits remained below their maxima. | Patched in `7d52689`: JSON-encoded size is checked; warning begins at 87.5% of 4,194,304 bytes; oversized or unserializable writes are refused, preserving the last successful key value. No compaction or chunking exists. |
| High | One shared city per server; no independent player slots or selection menu. | Open release blocker. Current first player owns the active server city. Do not imply three slots or private co-op are implemented. |
| High | Procedural visuals can scale to large Part counts; no global visual budget or distance LOD. | Open release blocker for mobile/performance claims. Large-city counts and frame time are not measured. |
| Medium | Shutdown write retry duration can approach the configured close budget. | Needs a deadline-based Studio outage/throttling test and likely a bounded shutdown path. |
| Medium | Optional service init can leave partial feature degradation without a clear player-facing boot health summary. | Source has startup failure checks for required services; degraded optional features still need an explicit health/readiness report. |
| Medium | Current build has no Studio evidence for basic boot, two-client behavior, saves, mobile, or profiling. | All marked **not run** below. |

### Static remote coverage

Before the new permission remote, source checks found 53 RemoteFunctions and 11 RemoteEvents. This phase adds `SetGuestBuildPermission`, so current declarations are **54 RemoteFunctions + 11 RemoteEvents**. All RemoteFunctions are bound through the common rate-limit, bounded-argument, and `pcall` wrapper. `SetSimSpeed` has a separate explicit owner check; `AircraftInput`, `SetTool`, and `SetUtilityOverlay` are separately rate-limited and validated. Re-run the remote coverage scan after future remote changes. Static wrapper coverage does not prove each service-level validation, price, ownership check, or gameplay rule is correct.

### Current limits from Roblox documentation

Roblox documents a maximum DataStore value size of **4,194,304 characters/bytes per key** and notes that `HttpService:JSONEncode()` can estimate serialized payload size. The implementation uses JSON output byte length and blocks a write at the configured maximum; it does not reserve extra margin for engine serialization overhead. Keep saves comfortably below the warning threshold. [Roblox Creator Hub: Data store error codes and limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits)

## Changes implemented in this release pass

- Added server-authoritative, default view-only guest behavior with an owner-only opt-in for shared-city construction.
- Guest access to city queries and player-local vehicle/interior actions is separated from city mutation. Host-only controls remain blocked to guests.
- Save status no longer sends the owner’s saved settings to guests.
- Added a settings row for the owner’s guest-build permission.
- Added JSON-encoded DataStore size measurement, a warning at 87.5%, and a pre-write refusal at/above the 4 MiB key cap. Failed writes leave the previous good value intact and dirty state visible.
- Shortened the required onboarding path to camera → road → residential zone → first building. Existing lesson indices stay stable; budget, utilities, sewage, transit, and save become optional tips. Lesson text now refers to the bottom dock and touch gestures.
- Extended the existing WHY panel with one live-state-based next suggestion and a button that selects/opens the suggested construction tool; it does not place or fund actions. Placement network failures now tell the player the server did not confirm the action and suggest retrying.
- Fixed the host departure lock-loss/runtime issues in the preceding committed fix batch.
- Updated README and publishing notes to state the current release blockers.
- Added server-side broadcast-safe TextService filtering for city, district, and bus-route names, including legacy saved values; filtering failures use safe generated names for loaded data.

## Files changed

- `src/server/init.server.luau` — default-deny guest RemoteFunction policy and the permission setter.
- `src/server/Services/SaveDataService.luau` — per-recipient save status, guest permission state, and safe save-size checking.
- `src/shared/Remotes.luau`, `src/shared/Types.luau` — permission remote and status field.
- `src/shared/SaveConfig.luau` — DataStore size and warning thresholds.
- `src/client/Controllers/UIController.luau` — owner permission control, save-status tooltip, and shorter state-verified onboarding.
- `src/client/Controllers/PlacementController.luau` — actionable network failure message.
- `src/shared/ProgressionConfig.luau` — tutorial lesson text; indices remain stable for existing saves.
- `README.md`, `PUBLISHING.md`, `ASSETS_NEEDED.md`, `PHASE17.md` — release notes and operator guidance.

**New remote:** `SetGuestBuildPermission` (RemoteFunction).

## Save compatibility and owner/guest model

- Save schema remains **v4**; the permission toggle is session-only and is not stored in owner city data.
- The current key remains `u_<UserId>`. The new three-slot keys and migration are **not implemented**. Existing data is not moved or deleted by this phase.
- Only the host’s active city is persisted. Guests can only build after the host opts in; guest-created construction is therefore saved into the host city.
- When the host leaves, the service attempts to save the host city, ends the shared session, and does not load a guest save into that world. A failed final save preserves the last successful value; unsaved changes may be lost.
- Large-city compression/chunking is **not implemented**. Roblox automatically compresses DataStore storage; Creator Hub recommends storing uncompressed values and avoiding pre-compression overhead.

## Performance report

| City size | Instance count | Server tick time | Client memory / FPS | Status |
|---|---:|---:|---:|---|
| Small | Not measured | Not measured | Not measured | Studio test not run |
| Medium | Not measured | Not measured | Not measured | Studio test not run |
| Large / near configured caps | Not measured | Not measured | Not measured | Studio test not run; high Part-count risk |

Static risk estimate: each high-density building can create up to 128 window Parts at current visual caps, plus its body, floors, roof, and detail Parts. Road cells add multiple markings, edge lines, curbs, and crossing details. Configured save caps allow thousands of buildings and tens of thousands of road cells. These are source-derived bounds, not measured city totals or frame-time results. Do not claim 60 FPS desktop or 30 FPS mobile until captured in Studio MicroProfiler/device tests.

## Fidelity and readiness scorecard

Scores reflect current code, not planned work. `1` = largely absent; `5` = release-verified and mature.

| Area | Score | Current evidence / limit |
|---|---:|---|
| First-minute clarity | 2/5 | Shorter required tutorial and next-action tool jump added; still no title/menu, highlighted plot, or Studio comprehension test. |
| Core loop | 3/5 | Road/zone/growth/economy loop and server-authoritative rewards exist; time to first building is unmeasured. |
| Feedback / juice | 2/5 | Placement feedback, toasts, demand display, and milestone notification exist; no reliable first-home celebration, cost floaters, or full sound manager. |
| Progression | 3/5 | Milestones, goals, and city stages exist; short/session/long goal pacing is not tuned with players. |
| Replayability | 2/5 | Sandbox/scenarios/daily challenges/photo mode/city sharing are not implemented. |
| Stability | 2/5 | Hardened boot, remote wrapper, lock-loss handling, and Rojo build. Studio runtime and multiplayer remain unverified. |
| Saves | 2/5 | v4 validation/migration, session lock, autosave, and payload cap. No slots, byte compaction/chunking, or live DataStore verification. |
| UI | 2/5 | Existing management HUD and layered panels; no main menu/slot flow, responsive safe-area proof, or full Frame-built icon pass. |
| World visuals | 2/5 | Procedural city and road/building detail. Part budget, LOD, lighting review, and performance are unmeasured. |
| Gameplay depth | 3/5 | Aggregate economy, demand, services, transit, events, districts, and construction tools. No full per-citizen simulation or advanced road geometry. |
| Mobile | 1/5 | Landscape orientation configured; touch layout, safe areas, UIScale, and emulator behavior not verified. |
| Monetization readiness | 1/5 | No monetization implementation. This is safe from receipt exploits today, but no purchase/receipt flows exist. |

## Store page and visual direction drafts

The title below is a **working placeholder**. Choose and clear an original name before publishing.

**Working title:** `City Simulator` (not cleared as a public brand)

**Description draft:**

> Build a town one road at a time. Plan neighborhoods, connect essential services, balance a growing budget, and watch residents and businesses bring your city to life. Shape districts, solve traffic and utility problems, and grow toward new city milestones. Start small, learn as you build, and make the city your own.
>
> This is a strategy and construction experience. Cities are saved by the host of each active server session. Shared-city guests can build only when the host allows it.

**Suggested tags:** City Builder, Strategy, Simulation, Building, Management, Casual.

**Icon brief:** A crisp original skyline silhouette rising from a simple road-grid tile; use a small set of high-contrast colors, no words at icon scale, no borrowed logos or game-specific skyline.

**Thumbnail brief A:** A bright, readable before/after composition: a small road-and-home district in the foreground, a larger original procedural skyline behind it, and one clear construction highlight. Leave UI text out of the image.

**Thumbnail brief B:** A top-down planning view with three distinct district colors, visible road connections, and one highlighted growth area. Keep the city legible on a phone screen.

All art should be original or licensed, created at Creator Dashboard’s current recommended sizes, and reviewed in small Roblox listing previews before release. No asset IDs are embedded in source.

The game uses procedural Roblox Parts and built-in fonts/materials. It does not reproduce commercial game assets or support a 100k individually simulated population. The supplied reference screenshots remain review references only; no screenshot or extracted art was imported into the Roblox place.

## Roblox Studio release checklist

Use a **separate published test experience** with API Services enabled. Never run destructive save tests against production player data.

| Test | Performed here? | Studio procedure |
|---|---|---|
| Rojo place build | Yes | `rojo build default.project.json -o CitySimulator.rbxlx` |
| Diff whitespace check | Yes | `git diff --check` |
| Play Solo boot / no duplicate HUD | No | Confirm map/remotes, one `CityHUD`, no errors, and loading completes. |
| New-player first 10 minutes | No | Verify road → residential zone → first building onboarding, optional later tips, readable first milestone, and no dead end. |
| New city save/rejoin | No | Build, manual save, stop, rejoin, compare money/roads/zones/buildings. |
| Old v4 save migration | No | Use disposable known v4 data and confirm current validation without data loss. |
| Save near and over size threshold | No | Exercise warning and refused-write paths; confirm previous good value remains readable. |
| Two-client host/guest | No | Confirm guests default view-only, host opt-in allows building, host-only economy/undo remain denied. |
| Host leave/save success and failure | No | Confirm session ends, no guest city is loaded, and failed writes preserve last good data. |
| Lock contention / lock loss | No | Two servers for the same test user; confirm second lock denial and read-only freeze on lost lock. |
| Remote fuzz / invalid bounds | No | Send NaN, infinity, deep/large tables, invalid enums, and out-of-map coordinates; confirm no mutation/errors. |
| Desktop and mobile emulator | No | Test safe areas, touch target size, orientation, overlays, panels, pinch zoom, and two-finger pan. |
| Low-end and large-city performance | No | Capture Part count, server tick time, MicroProfiler, client memory and FPS at small/medium/large sizes. |
| Public listing review | No | Set original title, description, icon, thumbnails, player cap, maturity, privacy, devices, and private-server settings. |

## Build and checks performed in this workspace

- `rojo build default.project.json -o CitySimulator.rbxlx` — **passed** after each source batch.
- `git diff --check` — **passed**.
- Source review of save locking, guest permissions, remote bindings, and byte-size guard — **completed**, static only.
- Roblox Studio Play Solo, Start Server, DataStore, device emulator, low-end device, and performance profiling — **not run**.
- Luau analyzer/type checker — **not run**; Rojo build verifies project serialization, not runtime semantics.

## Phase 18 roadmap

1. Implement three owner save slots and an original title/menu flow. Slot 1 must read legacy `u_<UserId>` data and only mark migration complete after a verified slot-1 write; preserve the legacy key as recovery until that succeeds.
2. Resolve the world/session model: one active host city per server with clear visits/permissions, or isolated/reserved servers for independent cities. Keep the agreed host-leave save-and-end behavior.
3. Add menu state for new/load/settings/help/credits and safe DataStore failure/retry messaging; never create over unreadable saves.
4. Add city instance budgets and distance-based visual LOD, then capture small/medium/large Studio performance metrics and test mobile.
5. Add compact/delta-friendly serialization only after baseline sizes are measured; add migrations and rollback checks for every schema/key change.
6. Run the Studio checklist with 2+ clients and a disposable test experience. Reassess go/no-go only after these results are recorded.

## Original assets and identity

`ASSETS_NEEDED.md` lists optional original art/audio, with no fabricated asset IDs and silent/procedural fallbacks. “City Simulator” is only the working project label; the public title, icon, and store-page identity still need creator selection and review before listing.
