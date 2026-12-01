# CitySimulator RC Closeout Progress Log (Prompt D)

> Base branch: `rc/closeout` created from `d2950ab` (which contains Prompt B final code/docs commit `e9c123b` and only updates `PROGRESS_B.md`).
> Precondition verified: restored 3 EOF blank-line files (`BUILDING_VARIANTS.md`, `src/server/Services/ReleaseAnalytics.luau`, `src/shared/Log.luau`) after confirming `git diff -w --ignore-blank-lines` was empty; clean tree, `rojo build` exit 0, `stylua --check src tests` exit 0, `PROGRESS.md` contains `PROMPT A COMPLETE`, `PROGRESS_B.md` contains `PROMPT B COMPLETE`, `PROGRESS_C.md` does not exist.
> Line-ending check: `git config core.autocrlf` effective=`true` (inherited from system git config; local & global unset). Files use LF (`CRLF=0`); to prevent editor/git drift without touching global config, consider a repo `.gitattributes` or `git config --local core.autocrlf input` (not modified here).

## Queue

### Stage 1: Scope audit of earlier work (read-only)
- [x] 1.1 List every file changed since commit `22ff4fc` under save, slot, migration, lease, DataStore, economy, or Remotes code; say what changed and whether it matches an approved decision.
- [x] 1.2 Show the full diff of `src/server/init.server.luau`; classify every change (remote/validation change vs read-only passthrough) and flag anything loosening validation.
- [x] 1.3 Confirm every earlier "forbidden area" claim by diff, not by report; fix or revert any violation in its own commit.

### Stage 2: Items Prompt B marked BLOCKED
- [x] 2.1 Mobile default quality (was Stage 3.7): new mobile players start on Low/Medium without changing any existing player's saved setting and without a schema bump; prove via Lune tests (existing saves keep stored value, v1–v5 unchanged, saved `2` stays `2`, missing field default documented).
- [x] 2.2 Logging in save and economy services (was Stage 6.2): replace noisy/per-tick prints with `Log.luau` only (zero logic/return/error changes; prove by diff + `rojo build` + all Lune suites).
- [x] 2.3 Broke-with-no-income (was Stage 4.6): write `ECONOMY_RECOVERY_PROPOSAL.md` with 2–3 options (exploit risk, EconomyService hook, server validation, frequency, economic effect) and STOP implementing any money source. *(HARD STOP — design proposal written; zero economy/money code implemented pending user approval.)*

### Stage 3: Remote and security re-audit
- [x] 3.1 Rebuild remote audit table for EVERY RemoteEvent/RemoteFunction (`type`, `range`, `NaN/inf`, `bounds`, `permission`, per-player `rate limit`, caller).
- [x] 3.2 Confirm client can never set money, prices, population, or save data.
- [x] 3.3 Adversarial client mental review (placement spam, huge/NaN coords, negative amounts, rapid undo/redo, rapid saves, guest calling host-only remotes, rapid enter/exit, calls before city ready); fix any gap in smallest commit or hard-stop.
- [x] 3.4 Confirm server caps on Parts, vehicles, pedestrians, mega-projects, and interiors.

### Stage 4: Save and data checks
- [x] 4.1 List every DataStore key pattern and writer.
- [x] 4.2 Confirm no `GetAsync` then `SetAsync`/`RemoveAsync` split, legacy key never written, failed load never writes to slot, rejected oversize write never replaces last good save.
- [x] 4.3 Confirm `BindToClose` finishes within time limit and host-leave evacuates players, saves, and shows session-end screen.
- [x] 4.4 Confirm no interior or presentation state is written to saves.
- [x] 4.5 Re-run synthetic save-size measurement and paste per-section byte breakdown (small, medium, large); propose compaction only if large > ~50% of 4 MB.

### Stage 5: Release candidate verification
- [ ] 5.1 Run `git diff --check`, `rojo build`, `stylua --check src tests`, `selene src`, `luau-analyze` (pure modules + client/server, noting which could not type-check), and every Lune suite; paste real output.
- [ ] 5.2 Report Selene warnings grouped by rule; fix any real bugs and list the rest.
- [ ] 5.3 Confirm every `ReleaseConfig` flag and default (`false` for all new features).
- [ ] 5.4 Search for leftover debug code, TODO/FIXME, placeholder text, empty-asset references shown to players, and no-op buttons.
- [ ] 5.5 Confirm `VERSION` consistency across `ReleaseConfig`, Credits, save metadata, and docs (do not bump unless asked).

### Stage 6: Docs and handoff
- [ ] 6.1 Update `TEST_PLAN.md` with consolidated, ordered Studio test list (all `"Not run"`).
- [ ] 6.2 Update `PUBLISHING.md` (Creator Dashboard checklist, maturity notes, privacy/data notes including retained staging copies & slot backups, test-experience-first rollout, emergency runbook + v5 rollback).
- [ ] 6.3 Update `QUALITY_SCORECARD.md` using only verified evidence.
- [ ] 6.4 Update `RELEASE_NOTES.md` and `README.md` (accurate phase list).
- [ ] 6.5 Write Known Issues list (`blocker` / `should-fix` / `acceptable`).

---

## Observed Results & Step Notes

### Stage 1: Scope Audit (Read-Only, `git diff 22ff4fc..HEAD`)
- **1.1 Save/Slot/Migration/Lease/DataStore/Economy/Remotes files changed since `22ff4fc`:** **None (0 files)**. `git diff 22ff4fc..HEAD` returned empty for `SaveDataService.luau`, `SaveValidator.luau`, `SaveConfig.luau`, `Remotes.luau`, `EconomyService.luau`, `SlotStorageService.luau`, `LegacyMigrationService.luau`, `SlotStorageCore.luau`, `SlotMigrationCore.luau`, `SlotDeletionCore.luau`, `SlotDataIntegrity.luau`, `LargeBuildingRules.luau`, `InteriorService.luau`, `InteriorRoom.luau`, `InteriorRules.luau`, and `InteriorController.luau`.
- **1.2 Full `src/server/init.server.luau` diff classification (9 hunks, zero remotes added/changed/removed, zero validation loosened):**
  1. Imports (`+RunService`, `+Log`, `+ReleaseAnalytics`) — read-only.
  2. `safeInit` failure catch (`ReleaseAnalytics.recordServerError`) — read-only telemetry passthrough (default OFF).
  3. Post-`SaveData` init (`ReleaseAnalytics.init()`, `RunService:IsStudio()` `StudioPerfHarness.init`) — gated startup hooks only.
  4. `bindRF` `pcall` failure (`ReleaseAnalytics.recordServerError`) — read-only telemetry passthrough; validation/return unchanged.
  5. `PlaceRoad` post-`afterMutate()` (`ReleaseAnalytics.record(player, "FirstRoad", true)`) — read-only telemetry.
  6. `PlaceZone` post-`afterMutate()` (`ReleaseAnalytics.record(player, "FirstZone", true)`) — read-only telemetry.
  7. `SetPlayerSettings` post-`SaveDataService.setSettings` (`TrafficSimulationService`/`StreetFurnitureService`/`CitizenPresentationService.setQuality`) — read-only presentation passthrough on already-clamped `normalizedSettings.visualQuality` (`1..3`).
  8. `SetTutorialProgress` post-`SaveDataService.setTutorialProgress` (`ReleaseAnalytics.record(player, "TutorialComplete", true)`) — read-only telemetry.
  9. Ready banner prints switched to `Log.debug` — logging only.
- **1.3 Forbidden area claim verification:** Confirmed by raw `git diff`; `BuildingVisualFactory.luau` touched only single-cell `build()` behind `ENABLE_FACADE_STYLES = false` (`buildOfficeTower` untouched). Zero violations found; no reverts needed.

### Stage 2: Prompt B Blocked Items Closeout (`6b330e2`, `24ccbd8`, `af9c21b`, `ECONOMY_RECOVERY_PROPOSAL.md`)
- **2.1 Mobile Default Quality (`6b330e2`, tests `24ccbd8`)**:
  - `SaveValidator.luau`: `defaultSettings().visualQuality = nil` (no schema bump, already optional `number?` in `Types.PlayerSettings`); `validate()` preserves explicit saved values `1`/`2`/`3` verbatim (`2` stays `2`) and keeps missing fields `nil` (documented runtime fallback `VisualConfig.DEFAULT_QUALITY` = `2` Medium).
  - `FirstCityRules.luau`: Added pure `resolveInitialVisualQuality(savedQuality, isMobile, isNewCity)` returning `(1, true)` ONLY when `savedQuality == nil and isNewCity and isMobile`, `(saved, false)` for any saved quality, and `(2, false)` otherwise.
  - `UIController.luau`: In `applySaveStatus`, resolves once on new mobile cities (`status.ready and status.isOwner and status.message == "New city created"` and `TouchEnabled and not KeyboardEnabled`) and persists once via existing `SetPlayerSettings` (silent).
  - Verification (`24ccbd8`): `rojo build` exit 0, `stylua --check src tests` exit 0, `selene` 0 errors, `luau-analyze FirstCityRules.luau tests/FirstCityRules.test.luau` exit 0, `SaveValidator.test.luau`: **28 checks passed**, `FirstCityRules.test.luau`: passed, all 8 Lune suites exit 0. Studio mobile check → `Not run`.
- **2.2 Logging in Save & Economy Services (`af9c21b`)**:
  - `EconomyService.luau` (7 `print` → `Log.debug` + `Log` require) and `SaveDataService.luau` (3 `print` → `Log.debug` + `Log` require). Verified by `git diff` that ZERO logic, return values, or error paths changed.
  - Verification (`af9c21b`): `rojo build` exit 0, `stylua --check src tests` exit 0, `selene` 0 errors (1 pre-existing warning on `lockThread`), all 8 Lune suites exit 0.
- **2.3 Broke-with-no-income (HARD STOP — proposal only)**:
  - Authored `ECONOMY_RECOVERY_PROPOSAL.md` comparing Option A (1x Emergency Bond `$5k` + `10%` fee), Option B (Upkeep Freeze + `75%` Emergency Bulldoze — zero new remote/save field), and Option C (1x Empty-Map `$1k` Stipend). Zero money/economy implementation written.

### Stage 3: Remote & Security Re-Audit (`3071fbb`, `REMOTE_AUDIT.md`)
- **3.1–3.2 Complete Coverage & Server Authority**: Audited all 58 `RemoteFunction`s + 11 `RemoteEvent`s in `src/shared/Remotes.luau` and `src/server/init.server.luau`. Confirmed zero remotes allow clients to pass money, prices, population, or save blobs.
- **3.3 Adversarial Review Gaps Found & Patched (`3071fbb`)**:
  - **Pre-`worldReady` mutation gap:** 19 non-placement mutating/world handlers (`SetTaxRates`, `SetPlayerSettings`, `SetGuestBuildPermission`, `SetTutorialProgress`, `SetCityName`, `SetServiceBudgets`, `*District*`, `SetSpecialization`, `SetAutoTrade`, `SetWeather`, `RebuildStreetFurniture`, `PurchaseVehicle`, `DismissCityEvent`, `EnterVehicle`) previously lacked `worldGate()`, and `SetSimSpeed` lacked `isSessionEnded()` / `isWorldReady()`. Patched centrally in `bindRF` via `PRE_READY_ALLOWED` allowlist and explicit guards in `SetSimSpeed`.
  - **Manual save spam gap:** `RequestManualSave` previously used the default `5 burst / 3/s` bucket; tightened in `rateOk` to `1 burst / 0.1/s` (10-second per-player cooldown).
  - **Verified intact:** `safeRemoteArgs` rejects `NaN`, `±inf`, `|n| > 1e9`, strings `> 256`B, tables depth `> 8` / size `> 4096` / nodes `> 10000`; `EnterInterior`/`ExitInterior` use `InteriorRules.consume` (`3` burst / `2/s`); guests blocked from all host-only remotes by default-deny `bindRF`.
  - Verification (`3071fbb`): `rojo build` exit 0, `stylua --check src tests` exit 0, `selene init.server.luau` 0 errors (2 pre-existing shadowing warnings), all 8 Lune suites exit 0. Studio fuzzing (`REM-1`) → `Not run`.
- **3.4 Server Caps Confirmed**:
  - Parts: `LargeBuildingRules.EXTERIOR_PART_BUDGET = 24`; `FacadeStyle.BUDGETS` (`12..34` Low / `18..118` Med–High); `StreetFurnitureService` (`40/50/0` Low, `120/180/60` Med, `160/240/80` High); `LandscapingService.MAX_TREES = 2500`.
  - Vehicles: `TrafficConfig.MAX_ACTIVE_VEHICLES = 80`, pooled visuals `30/60/80`, `MAX_BUSES_PER_ROUTE = 4`, `MAX_BUS_ROUTES = 50`; playable `MAX_CARS_PER_CITY = 6`, `MAX_PERSONAL_CARS = 2`.
  - Pedestrians: `PED_MAX_LOW = 15`, `MED = 40`, `HIGH = 55`.
  - Mega-projects: `MAX_ACTIVE = 12`, total `<= 24`.
  - Interiors: `3` active rooms / `8` occupants (`1` room / `4` occupants on Low).

### Stage 4: Save & Data Checks (Code Audit + Lune Save-Size Measurement)
- **4.1 DataStore Key Patterns & Writers (3 DataStores):**
  - `CitySimulator_City_v1`:
    - `u_<UserId>` (legacy single-city): **Read-only** (`LegacyMigrationService:145` `GetAsync`); **0 writers**.
    - `u_<UserId>_s<1..3>` (active slot): Written by `SaveDataService.saveNow` (`SetAsync`, exclusive lease refreshed immediately prior), `SaveDataService.beginSession` (`UpdateAsync` `replaceTombstoneTransform`), `SaveDataService.deleteCitySlot` (`UpdateAsync` conditional tombstone on fingerprint match), `LegacyMigrationService.migratePlayer` (`UpdateAsync` write-if-empty & conditional `addMarker`).
    - `u_<UserId>_s<1..3>_stage_<checksum8(copyId)>_<sourceChecksum8>`: Written once via `UpdateAsync` write-if-empty by `LegacyMigrationService`; retained permanently.
    - `u_<UserId>_s<1..3>_b<timeHex>_<attemptHex>_<checksum8>[_<token4>]` (<=50 chars): Written once via `UpdateAsync` write-if-empty by `SaveDataService.deleteCitySlot`; retained >=30 days.
    - *(Note: `SlotStorageCore.deletedKey` is an unused helper with 0 callers.)*
  - `CitySimulator_SlotIndex_v1`:
    - `u_<UserId>`: Written exclusively via `SlotStorageService.writeSummary` (`UpdateAsync` + post-write `GetAsync` verify), called by `SaveDataService` and `LegacyMigrationService`.
  - `CitySimulator_Lock_v1`:
    - `u_<UserId>`: Written via `UpdateAsync` by `LegacyMigrationService` (`acquireLegacyLock` / `releaseLegacyLock`).
    - `u_<UserId>_s<1..3>`: Written via `UpdateAsync` by `SaveDataService` (`tryAcquireLock`, `refreshLock`, `releaseLock`) and `SlotStorageService` (`acquire`, `refresh`, `release`).
- **4.2 Safety Invariants Confirmed:**
  - **Zero `GetAsync` → `SetAsync`/`RemoveAsync` split:** `RemoveAsync` has **0** call sites in `src/`. All read-modify-write paths use `UpdateAsync`. The sole `SetAsync` (`SaveDataService.luau:181,837`) writes the lease-holder's authoritative world state immediately after atomic `refreshLock()` (`UpdateAsync`); lock loss aborts write via `freezeAfterLockLoss()`.
  - **Legacy key never written:** `u_<UserId>` in `CitySimulator_City_v1` is read-only (`LegacyMigrationService.luau:145`).
  - **Failed load never writes to slot:** Every failure path in `SaveDataService.beginSession` (lock fail, index mismatch, tombstone conflict, `getAsync` fail, `SaveValidator.validate` fail, `canLoadLargeBuildings` fail, `applyBlob` pcall fail, host disconnect mid-load) keeps `loadSucceeded = false`, releases the lock, and returns `false`. All save paths (`saveNow`, `markDirty`, autosave, `endSession`, `BindToClose`) require `loadSucceeded == true`.
  - **Oversize writes never replace last good save:** `SaveDataService.saveNow` encodes JSON and checks `saveBytes >= SaveConfig.MAX_SAVE_BYTES` (`4,194,304`) BEFORE `refreshLock()` or `setAsync()`, aborting with `"Save too large ... Last good save kept."` `SlotMigrationCore` similarly rejects `>= 4_194_304` before any write.
- **4.3 `BindToClose` & Host-Leave Flow Confirmed:**
  - `SaveDataService` `BindToClose` (`SaveDataService.luau:1633-1664`) caps wait for an in-flight save at `SaveConfig.BIND_TO_CLOSE_BUDGET = 8`s, then executes `saveNow("shutdown")` + `releaseLock()` (retry sleep ceiling `~3.5`s + `0.6`s -> fits well inside Roblox's 30s shutdown ceiling; note `saveNow` does not enforce `deadline` internally during severe RPC stalls). `InteriorService` `BindToClose` (`InteriorService.luau:482-485`) synchronously sets `closed = true` and runs `evacuateAll()`.
  - Host leave (`SaveDataService.endSession` + `InteriorService.endSession` + `InteriorController`): saves via `saveNow("leave")` (releases lock on success, retains lease to expiry if final save failed), freezes simulation/traffic/environment, releases vehicles, evacuates all players from interiors, sets `CityFinalSaveSucceeded` and `InteriorCitySessionEnded = true` on remaining guests, and shows the `CitySessionEnded` modal (`InteriorController.luau:222-278`, mounted unconditionally regardless of `ENABLE_TOWER_INTERIORS`) with accurate save-status text and `"Return to Menu"` teleport button. Runtime Studio check → `Not run`.
- **4.4 Zero Interior or Presentation State in Saves:** Inspected `captureBlob()` (`SaveDataService.luau:354-415`) and all 14 `export*` service functions. `InteriorService`, `TrafficSimulationService`, `PlayableVehicleService`, `CitizenPresentationService`, `StreetFurnitureService`, `BuildingVisualFactory`, `GameplayModeService`, `IncidentService`, `DisasterService`, `CityEventService`, `ConstructionHistoryService`, and `ReleaseAnalytics` write zero state to saves (only user preference flags in `progression.settings` and existing deterministic building `styleSeed`).
- **4.5 Synthetic Save-Size Measurement (Lune `@lune/serde` compact JSON matching `tests/StudioSaveSizeHarness.server.luau` + `SaveValidator.validate`; Studio `HttpService:JSONEncode` `SIZE-1` remains `Not run`):**
  - **Small** (200 roads, 120 zones, 80 buildings, 300 conduits, 100 trees, 80 terrain): **`36,738` B (`35.88` KiB, `0.88%` of 4 MiB)** — buildings `15,838`, roads `7,209`, zones `4,739`, utilities `4,597`, terrain `1,693`, landscaping `1,519`, progression `346`, meta `108`, services `83`, economy `77`, tradeState `46`, transit `24`, environment `4`, districts/attractions/megaProjects `2` each.
  - **Medium** (1,200 roads, 700 zones, 500 buildings, 1,800 conduits, 900 trees, 700 terrain): **`231,784` B (`226.35` KiB, `5.53%` of 4 MiB)** — buildings `99,885`, roads `43,353`, utilities `29,117`, zones `28,253`, terrain `15,501`, landscaping `14,531`, progression `346`, meta `108`, services `83`, economy `77`, tradeState `46`, transit `24`, environment `4`, districts/attractions/megaProjects `2` each.
  - **Large** (3,000 roads, 2,000 zones, 1,500 buildings, 3,000 conduits, 2,500 trees, 2,000 terrain): **`626,922` B (`612.23` KiB, `14.95%` of 4 MiB)** — buildings `300,371`, roads `110,125`, zones `80,958`, utilities `48,493`, terrain `45,489`, landscaping `40,343`, progression `346`, meta `108`, services `83`, economy `77`, tradeState `46`, transit `24`, environment `4`, districts/attractions/megaProjects `2` each.
  - **Compaction decision:** Large is `14.95%` of 4 MiB (well below 50% / `2 MiB` threshold) → **No compaction needed or proposed.**
