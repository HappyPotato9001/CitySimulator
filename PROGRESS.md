# CitySimulator Safety-Critical Progress Log (Prompt A)

> Resumable queue for safety-critical work. Resume from the first unchecked `[ ]` item.
> Before starting any new stage, re-read **STANDING RULES** and **HARD STOPS**.

## Queue

### Stage 0: Orient (read-only)
- [x] 0.1 Report branch, `git status`, `git stash list`, last 30 commits, commits for slots/migration/title menu/tooling, and what `PROGRESS.md` says is done.
- [x] 0.2 List uncommitted or stashed changes grouped by area, what each does, and whether it matches APPROVED DECISIONS.
- [x] 0.3 Update `PROGRESS.md` with the full queue; park unreviewed uncommitted changes on a named branch (`parked/codex-uncommitted-wip` @ `8863a60`) without committing wholesale.
- [x] 0.4 Create working branch `safety/slots-migration-tooling` from committed slot work (`0356a9f`, never from a stash or review branch) and confirm base in two lines.

### Stage 1: Tooling (install approved for exactly the four tools)
- [x] 1.1 Confirm `gh --version` and login (else hard stop).
- [x] 1.2 Verify SHA-256 against `TOOLING_LOOKUP.md` and `tar -tf` listing for all 4 archives (StyLua 2.6.0, Selene 0.32.0, Luau 0.748, Lune 0.11.1) extracted to repo-local `.tools/` (no PATH/registry changes).
- [x] 1.3 Confirm `.tools/` in `.gitignore` (not lock file) and commit `.tools/tools.lock.md` and `scripts/install-tools.ps1` if updated.
- [x] 1.4 Verify/fetch Selene Roblox API dump once from approved URL (`https://raw.githubusercontent.com/CloneTrooper1019/Roblox-Client-Tracker/roblox/API-Dump.json`), record URL/time/size/SHA-256 in `.tools/tools.lock.md`, generate standard library with Selene's own generator, commit generated library and `selene.toml`, keep raw dump out of git.
- [x] 1.5 Run `stylua --check` and make a formatting-only commit if needed.
- [x] 1.6 Run `selene src`; fix real errors, justify suppressions inline.
- [x] 1.7 Run `luau-analyze` on `src/shared`, `src/server`, `src/client`.
- [x] 1.8 Run Lune on pure-logic tests; isolate/mark Roblox-API tests Studio-only; report bugs separately from style fixes.

### Stage 2: Land slots and migration
- [x] 2.1 Audit & harden slot delete (verified backup with <=50-char unique key per attempt, pure non-yielding conditional `UpdateAsync` tombstone, retry once on change, lease holder only, fresh reads `UseCache = false`, resumable & idempotent repeat, no purge, conditional restore only into matching tombstone, deleting slot 1 never re-triggers migration; fix blocker bugs in `SaveDataService.luau` occupied-slot `Load` and `New` over tombstone).
- [x] 2.2 Audit & harden staged migration (read legacy once, normalize, checksum, deterministic staging key + verify, index `"copying"`, markerless slot copy from staging + verify, conditional marker via `UpdateAsync` returning `nil` on mismatch + verify, index `"complete"` with `retained = true`, staging retained, retry resumes from staging without rereading legacy, missing/corrupt staging fails closed, markerless checksum check/conflict, slot 1 blocked from load/autosave while `"copying"` with menu text `"Finishing your city upgrade"`, legacy untouched, marker survives autosave, complete+staging present = no resume/rewrite).
- [x] 2.3 Confirm marker order fix in a new commit; document whether marked-but-unverified data could exist in a real DataStore and provide manual cleanup procedure (no auto-repair).
- [x] 2.4 Verify selective stash review (`stash@{0}`): confirm all 6 approved items are landed and bad `GetAsync` -> `RemoveAsync` stays excluded.
- [x] 2.5 Verify optional `retained` field per Decision 3; verify/document whether the committed index validator strips or rejects it and record in runbook.
- [x] 2.6 Expand interleaving mock DataStore tests covering every required delete & migration crash point, corrupt staging, legacy changing mid-migration (staging wins), double run, corrupt legacy never marked, v1-v4 sources, failed load never writes, slot 2 not writable while slot 1 active, lease expiry mid-delete, marker & `retained` surviving autosave/index rewrites, slot 1 blocked while `"copying"`, delete repeat idempotency, New over tombstone.
- [x] 2.7 Update `TEST_PLAN.md` (new cases `"Not run"`), `SLOT_MIGRATION_PLAN.md`, `PUBLISHING.md` runbook (conflict state, retained staging copies list/verify, manual restore, player-data deletion covering legacy/slot/backups/retained staging), `QUALITY_SCORECARD.md`; verify `PHASE18_PROPOSAL.md` in its own docs commit.
- [x] CHECKPOINT 1: Write report into `PROGRESS.md` (commit list, pasted tool outputs, condition-to-test mapping table, direct answers to the 3 safety questions).

### Stage 3: Tower pilot and v5 saves (new branch from Stage 2 result)
- [x] 3.1 Verify how Phases 13/14 added optional v4 fields and prove why v5 bump is required (old v4 strips `largeBuilding` via field whitelist and rejects `schemaVersion > 4`).
- [x] 3.2 Verify/harden `office_tower_2x2` behind `ReleaseConfig.ENABLE_LARGE_BUILDINGS = false`, footprint cell reservation blocking 1x1 zoned growth, demolish refund returning cells to Commercial.
- [x] 3.3 Verify/harden save per Decision 4 (anchor, templateId, rotation only; lazy v5; old v4 rejects v5; flag OFF preserves towers and never autosaves without them).
- [x] 3.4 Verify existing commercial job/occupancy reuse only, undo/redo cleanly disabled for large buildings, procedural visuals within Part budgets/quality tiers with stable seeds.
- [x] 3.5 Land & expand tests (`tests/SaveValidator.test.luau`, `tests/LargeBuildingRules.test.luau`) covering all Stage 3.5 cases; add v5 rollback/backup note to `PUBLISHING.md`.

### Stage 4: Entering buildings (character walks into buildings)
- [x] 4.1 Audit current enter/exit path (prompt placement, teleport, camera, controls, failsafes, remote validation) and record it.
- [x] 4.2 Verify/harden entry (ProximityPrompt, F key, 44x44 px touch button near door) and exit (exit pad, always-visible Exit button, key).
- [x] 4.3 Verify/harden server validation on every entry/exit remote (type, range, NaN/inf, building exists & enterable, distance to door, not already inside, per-player rate limit).
- [x] 4.4 Verify/harden no-trap failsafes (return to exterior door on error, cleanup, mode change, respawn, death, disconnect; failed entry leaves player outside with plain message).
- [x] 4.5 Verify/harden deterministic interiors from seed and type (residential, shop, office; tower lobby with elevator to instanced floors behind default-OFF flag) with bounded Part counts; fix upper-floor lift cleanup bug.
- [x] 4.6 Enforce Decision 5 hard caps (3 active interiors/server, 8 occupants each; Low tier 1/4; cap hit = `"too busy"`, stay outside; clean up when empty).
- [x] 4.7 Verify real data only in interiors (jobs, filled jobs, open/closed, occupancy).
- [x] 4.8 Verify multiplayer rules (demolish evacuates first; host leave evacuates + guest session-end screen with save outcome and Return to Menu; shutdown evacuates; saves write no interior state).
- [x] 4.9 Verify Interior HUD (name, floor, Exit) using Theme tokens and Studio-only counters (`RunService:IsStudio()`).
- [x] 4.10 Add/expand tests, update `TEST_PLAN.md` (all `"Not run"`), and write full trap-check list.

### Stage 5: Remote, DataStore, and save-size review
- [x] 5.1 Build complete Remote Audit Table for EVERY RemoteEvent/RemoteFunction (type, range, NaN/inf, bounds, permission, rate limit); fix gaps in small commits; confirm client can never set money/prices/population/save data; confirm server caps on Parts, vehicles, pedestrians, mega-projects.
- [x] 5.2 Audit & harden DataStore safety (versioned keys, retry with backoff, budget checks, size warning before 4 MB with oversize write never replacing last good save, `BindToClose` finishing in time, graceful `"server updating, your city is saved"` shutdown notice).
- [x] 5.3 Audit Studio-gated synthetic save-size harness (in memory, never saved, small/medium/large with per-section byte breakdown; note Studio run `"Not run"`; do not implement compaction).
- [x] 5.4 Confirm all player-typed text shown to others is `TextService`-filtered with `pcall` and a safe fallback.
- [x] 5.5 Update `PUBLISHING.md` emergency runbook, `TEST_PLAN.md`, `QUALITY_SCORECARD.md`.

### Final Report (Prompt A)
- [x] Write Final Report and append `"PROMPT A COMPLETE"` + final commit hash to `PROGRESS.md`.

---

## Hard Stops Recorded
- **Studio-only runtime verification (Standing Hard Stop)**: Roblox Studio is not available in this CLI environment; all Studio tests (`tests/StudioSelfTests.server.luau`, `tests/StudioSaveSizeHarness.server.luau`, live UI/touch/two-client/DataStore outage playtests) are recorded as `"Not run"` and listed in the Final Report handoff checklist.

---

## Observed Results & Step Notes

### Stage 0: Orient (read-only)

#### 0.1 Repository state at intake
- **Intake branch**: `codex/release-candidate-pilot` at `0356a9f` (`test: assert lazy v4 for ordinary migrated cities`).
- **All branches at intake**:
  - `master` = `bf49803`
  - `codex/slot-migration-pending-review` = `bf49803`
  - `codex/slot-migration-atomic-fixes` = `64cc764`
  - `codex/phase18-multicell-ui` = `3e09aa3`
  - `codex/release-candidate-verified` = `cabe82e`
  - `codex/release-candidate-pilot` = `0356a9f`
- **`git status` at intake**: 14 modified tracked files (`GameplayModeController.luau`, `InteriorController.luau`, `Keybinds.luau`, `UIController.luau`, `BuildingService.luau`, `BuildingVisualFactory.luau`, `EconomyService.luau`, `InteriorService.luau`, `SaveDataService.luau`, `SimulationService.luau`, `SlotStorageService.luau`, `StreetFurnitureService.luau`, `init.server.luau`, `ReleaseConfig.luau`) and 3 untracked files (`src/server/Services/ReleaseAnalytics.luau`, `src/shared/Log.luau`, `tests/SaveValidator.test.luau`).
- **`git stash list`**: `stash@{0}: On codex/slot-migration-pending-review: slot-migration-pending-review-delete-race` (based on `bf49803`, left untouched).
- **Last 30 commits on `codex/release-candidate-pilot`**:
  - `0356a9f` test: assert lazy v4 for ordinary migrated cities
  - `a298767` fix: reject nonintegral city save versions
  - `8c814c2` fix: preserve dirty edits, report final saves and fail closed on outages
  - `f65f8be` fix: verify migration writes against fresh reads and abort key conflicts
  - `1267c5d` test: distinguish interior spawns from the exit mat
  - `9b587d3` fix: return occupants who walk onto the exit mat
  - `5070597` perf: bound night lighting by distance and skip unchanged snapshots
  - `f37673b` test: exercise fixed facade mappings and Studio simulation parity
  - `4aaa7cb` feat: add default-off deterministic exterior palettes and tag light surfaces
  - `b54bc79` fix: stabilize pinch zoom and allow two-finger camera pan
  - `8df2d37` test: verify immediate slot reacquisition
  - `e6a96f9` fix: expire owned leases on release instead of canceling the write
  - `638c6c0` style: apply pinned StyLua to game sources and tests
  - `178e833` docs: track existing release guidance and observer sheet
  - `6a2f6ff` build: track the private candidate artwork and verification script
  - `1dc26ff` test: track existing interior, tower and guide suites
  - `179875c` feat: checkpoint existing tower, interior and first-session integration
  - `cabe82e` build: verify and install release tools from locked archives
  - `d74b774` docs: preserve the phase 18 building proposal
  - `725c7bf` docs: document migration retention and private test procedures
  - `92b8c2b` test: cover retained staging and failed verification reads
  - `6983ca3` fix: verify migration staging and retain completed copies
  - `2b35015` docs: confirm committed base of release branch
  - `b4778c0` docs: record release queue and slot ancestry
  - `3e09aa3` feat: add v5 large building save validation
  - `7bf999d` fix: keep construction panels clear of HUD bars
  - `64cc764` fix: resolve Studio runtime errors in UI and interactions
  - `339d78f` fix: use Studio lease fallback and stop menu redraws
  - `bc6e6cf` fix: keep Studio city list available without DataStores
  - `94c4fd0` docs: document slot recovery and migration gates
- **Key historical commits by area**:
  - **Tooling**: `857d881` (`build: add verified local Luau tooling`), `cabe82e` (`build: verify and install release tools from locked archives`), `638c6c0` (`style: apply pinned StyLua to game sources and tests`).
  - **Slots & title menu**: `fb4a487` (`feat: add slot index and lease storage`), `39b2193` (`feat: add city slots and title menu`), `f72b63e` (lease hardening), `2cb58b2` (atomic deletion), `bc6e6cf`/`339d78f`/`64cc764` (Studio fixes), `e6a96f9`/`8df2d37` (lease release expiration), `8c814c2` (dirty edits & outage fail-closed).
  - **Legacy migration**: `86c0333` (`feat: add verified legacy slot migration`), `300e743` (staged migration & marker order), `6983ca3`/`92b8c2b`/`725c7bf` (retained staging & `retained = true`), `f65f8be` (fresh migration reads & conflict abort), `0356a9f` (lazy v4 migrated test).
  - **Tower pilot & interiors**: `3e09aa3` (v5 validator), `d74b774` (`PHASE18_PROPOSAL.md`), `179875c`/`1dc26ff` (tower/interior/first-session integration & tests), `9b587d3`/`1267c5d` (exit mat fix), `a298767` (nonintegral schemaVersion reject).
- **What prior `PROGRESS.md` said**: Used an older 9-stage numbering and only had `0.1` and `0.2` checked off, even though Codex subsequently landed commits `6983ca3` through `0356a9f`.
- **Code-vs-docs mismatches spotted during intake**:
  1. `SaveDataService.luau:1009` rejects loading ANY occupied slot (`slotProbe` is only fetched when `action == "New"` or `not summaryOccupied`, then line 1009 rejects `action == "Load" and slotProbe == nil`).
  2. `SaveDataService.luau:1085-1103` attempts to clear a verified tombstone on `New` by returning `nil` from `UpdateAsync`, which cancels the write in Roblox DataStores and leaves the tombstone intact forever.
  3. `TitleMenuController.luau` does not show `"Finishing your city upgrade"` for slot 1 when `summary.migrationState == "copying"`.
  4. `LegacyMigrationService.luau` `addMarker` returns `current` instead of `nil` on conflict/mismatch inside `UpdateAsync`.
  5. `selene.toml` uses `std = "roblox"` without a repo-committed `roblox.yml` (relied on `%LOCALAPPDATA%\selene\roblox.yml`).
  6. `SaveDataService.luau:1591` `BindToClose` does not notify clients with `"server updating, your city is saved"`.

#### 0.2 Grouping of uncommitted & stashed changes
1. **`stash@{0}` (`slot-migration-pending-review-delete-race`, base `bf49803`)**:
   - Contains 6 good hunks (lease retention after failed host-leave save, `SelectCitySlot` read-only after host leave, index read-back verification, lease token check, duplicate `RequestSaveStatus` removal, slot 1 migration tombstone) — already landed on `0356a9f` (re-verified in Stage 2.4).
   - Contains 1 **REJECTED** hunk (`SaveDataService.luau` using `GetAsync` then `RemoveAsync` on delete) — violates Approved Decision 1. Stash remains unapplied.
2. **Uncommitted Group 1 — `SlotStorageService.luau` cloud fallback & fresh read**:
   - Blocks Studio memory fallback after any successful cloud index read (`cloudIndexRead`) and passes `freshRead` (`UseCache = false`) on `writeSummary` read-back verify.
   - **Verdict**: Matches Approved Decisions 1–3; selectively bring in during Stage 2.1.
3. **Uncommitted Group 2 — `tests/SaveValidator.test.luau`**:
   - Production Lune suite testing v1–v4 load, lazy v5, v4 rejecting v5, flag-OFF tower preservation, v5 JSON round trip, corrupt tower rejection.
   - **Verdict**: Matches Approved Decision 4 (Stage 3.5); selectively bring in during Stage 3.5.
4. **Uncommitted Group 3 — Tower Interiors (`ReleaseConfig.luau` `ENABLE_TOWER_INTERIORS = false`, `BuildingVisualFactory.luau`, `InteriorService.luau`, `InteriorController.luau`, `GameplayModeController.luau`, `Keybinds.luau`)**:
   - Adds default-OFF tower lobby entry prompt, `CFrame.lookAlong` door alignment, floor-2 lift with cap accounting, floor HUD & lift keybind. (Note: `InteriorService.luau` lift move-error branch has an upper-floor cleanup edge case to fix.)
   - **Verdict**: Matches Approved Decisions 4 & 5; selectively review, fix, and bring in during Stage 4.5.
5. **Uncommitted Group 4 — HUD layout flag (`ReleaseConfig.luau` `ENABLE_HUD_LAYOUT = false`, `UIController.luau`)**:
   - Adds Overview/Details inspect tabs and vertical desktop map-views bar.
   - **Verdict**: Out of scope for Prompt A; parked on `parked/codex-uncommitted-wip` (`8863a60`).
6. **Uncommitted Group 5 — `src/shared/Log.luau`, `src/server/Services/ReleaseAnalytics.luau`, hooks in `EconomyService`, `BuildingService`, `SaveDataService`, `SimulationService`, `init.server.luau`**:
   - Adds analytics event recording and log wrapper.
   - **Verdict**: Out of scope for Prompt A; parked on `parked/codex-uncommitted-wip` (`8863a60`).
7. **Uncommitted Group 6 — `StreetFurnitureService.luau` / `SimulationService.luau` server streetlight loop removal**:
   - Removes server `setLightsEnabled` loop and changes initial lamp head material to `SmoothPlastic` (client `EnvironmentController.luau` handles `CityStreetLight` tag).
   - **Verdict**: Out of scope for Prompt A; parked on `parked/codex-uncommitted-wip` (`8863a60`).

#### 0.3 & 0.4 Branch confirmation
- Unreviewed working-tree edits were parked cleanly on `parked/codex-uncommitted-wip` at commit `8863a60` (17 files), and `stash@{0}` remains unapplied.
- Working branch `safety/slots-migration-tooling` was created directly from committed commit `0356a9f` (`codex/release-candidate-pilot`), which descends linearly from `39b2193`, `64cc764`, and `cabe82e` (not from a stash or review branch).

### Stage 1: Tooling

#### 1.1 `gh` verification
```text
gh version 2.103.3 (2026-10-26)
github.com
  Logged in to github.com account HappyPotato9001 (keyring)
  Token scopes: 'gist', 'read:org', 'repo'
```

#### 1.2 Archive SHA-256 & `tar -tf` verification
All 4 archives in `tools/downloads/` match `TOOLING_LOOKUP.md` and `.tools/tools.lock.md`, and contain only expected binaries extracted into repo-local `.tools/` (no PATH or registry changes):
```text
ARCHIVE: tools\downloads\stylua-windows-x86_64.zip | SHA256: fd13b4014e3b779c244bbc03f2c282e357f15bc526de6a6fa5ecbc447538313c
  tar -tf: stylua.exe
ARCHIVE: tools\downloads\selene-0.32.0-windows.zip | SHA256: c8b693de81d0ddc11490d8e1170dd98d775c2b21431144bd8286f738ef416109
  tar -tf: selene.exe
ARCHIVE: tools\downloads\luau-windows.zip | SHA256: 072b06454fb0fa5c355a6aaae361a01c4d35d120a37d0fe4fd1a880a9ffebeab
  tar -tf: luau-analyze.exe, luau-ast.exe, luau-compile.exe, luau.exe
ARCHIVE: tools\downloads\lune-0.11.1-windows-x86_64.zip | SHA256: 83f1dc29d9e35c494907521f2ca6561f6c204fdf6f1b06525d2e9fdd1e6b4301
  tar -tf: lune.exe
```

#### 1.3 `.gitignore`, `.tools/tools.lock.md`, `scripts/install-tools.ps1`
- `.gitignore` already ignores `/.tools/*` while tracking `!/.tools/tools.lock.md`, and ignores `/tools/bin/` and `/tools/downloads/`.
- `scripts/install-tools.ps1` and `.tools/tools.lock.md` were already committed in `cabe82e`; `.tools/tools.lock.md` updated in `4bdee1c`.

#### 1.4 Selene Roblox standard library (commit `4bdee1c`)
- Approved API dump already locally cached at `.tools/API-Dump.json` (gitignored): URL `https://raw.githubusercontent.com/CloneTrooper1019/Roblox-Client-Tracker/roblox/API-Dump.json`, fetched `2026-12-01T01:51:42Z`, size `7,856,294` bytes, SHA-256 `87d2254558b271f700130cceaf05d77486a7821c6b1c5504997eaa0253bbb50d`.
- Generated library `roblox.yml` (`787,639` bytes, SHA-256 `a987468ac79f662f283d8d4cefd0070378f105154ed6fa305bbfbb411c55d248`, generated by `selene 0.32.0` `generate-roblox-std`) committed in `4bdee1c` alongside existing `selene.toml` (`std = "roblox"`).
- Offline verification with isolated empty `LOCALAPPDATA`: `AppData tmp files created: 0`, proving repo-local `roblox.yml` resolves with zero network calls. `git ls-files` confirms `.tools/API-Dump.json` is NOT tracked.

#### 1.5 StyLua check & line-ending commit (`f98185d`)
- Initial `stylua --check src tests` flagged 14 files exclusively due to Windows `core.autocrlf=true` writing CRLF vs `stylua.toml` `line_endings = "Unix"` (0 content diffs).
- Committed `.gitattributes` (`*.luau text eol=lf`) in `f98185d`; verified `stylua --check src tests` exits `0`.

#### 1.6 Selene (`selene src`)
```text
Results:
0 errors
134 warnings
0 parse errors
```
- Breakdown of warnings (all style/lint, 0 real bugs after inspecting `empty_if` and `shadowing` sites): `69 roblox_manual_fromscale_or_fromoffset`, `45 unused_variable`, `10 shadowing`, `4 deprecated (Enum.KeyCode.Unknown)`, `4 empty_if` (intentional comment-only guards), `2 manual_table_clone`.

#### 1.7 `luau-analyze` (fix commit `ba27d35`)
- **Bug found & fixed**: `src/shared/FacadeStyle.luau` line 4 (`zoneOffset` frozen table lacked `{ [string]: number }` indexer annotation). Fixed in `ba27d35`.
- Pure non-Roblox shared modules (`SlotStorageCore`, `SlotMigrationCore`, `SlotDeletionCore`, `SlotDataIntegrity`, `LargeBuildingRules`, `InteriorRules`, `FirstCityRules`, `FacadeStyle`): `luau-analyze` exits `0` (PASS).
- Full directory scans (`src/shared`: 485 error lines / 479 unknown Roblox globals & instance requires; `src/server`: 2476 error lines / 2234 unknown Roblox globals & requires; `src/client`: 1850 error lines / 1678 unknown Roblox globals & requires) exit `1` due to standalone CLI lacking Roblox API definitions and Rojo sourcemap — inconclusive rather than Studio type pass.

#### 1.8 Lune pure-logic tests & Rojo build
- `rojo build default.project.json -o CitySimulator.rbxlx`: `Built project to CitySimulator.rbxlx` (exit `0`).
- Pure-logic Lune test suites (7/7 PASS, 187 checks):
  - `FacadeStyle.test.luau`: `90 fixed facade mappings passed` (exit 0)
  - `FirstCityRules.test.luau`: `4/4 PASS` (exit 0)
  - `InteriorRules.test.luau`: `22 interior checks passed` (exit 0)
  - `LargeBuildingRules.test.luau`: `9 large-building rule checks passed` (exit 0)
  - `SlotDeletionCore.test.luau`: `10 pure deletion checks passed` (exit 0)
  - `SlotMigrationCore.test.luau`: `25 pure migration checks passed` (exit 0)
  - `SlotStorageCore.test.luau`: `27 pure slot checks passed` (exit 0)
- Studio-only Roblox-API test suites isolated as `"Not run"`: `tests/StudioFacadeHarness.server.luau`, `tests/StudioSaveSizeHarness.server.luau`, `tests/StudioSelfTests.server.luau`.

### Stage 2: Land slots and migration (CHECKPOINT 1)

#### 2.1–2.5 Summary of fixes & verifications
- **`b9a4988` (`SlotStorageService.luau`)**: Selectively brought in `cloudIndexRead` Studio fallback guard & `freshRead` (`UseCache = false`) from `parked/codex-uncommitted-wip`, extended `freshRead` to `getIndex` & `getIndexState`, and updated `acquire`/`refresh`/`release` `UpdateAsync` callbacks to return `nil` when rejected so contending servers never write.
- **`27d6263` (`SlotDeletionCore.luau`, `SaveDataService.luau`)**:
  - Fixed blocker bug (`SaveDataService.luau:1003`) where `action == "Load" and slotProbe == nil` rejected loading ANY occupied slot.
  - Fixed blocker bug (`SaveDataService.luau:1079-1109`) where `New` over a verified delete tombstone returned `nil` in `UpdateAsync` (canceling write); added pure `SlotDeletionCore.replaceTombstoneTransform` to atomically replace a matching verified tombstone with the new empty city blob and abort if concurrently restored.
  - Added compact `SlotDeletionCore.backupKey` (`<= 50` chars even for 16-digit UserIds), `UseCache = false` (`freshRead`) across all slot/backup reads, non-writing `return nil` on backup collision & lock contention, idempotent `writeEmptySummary`, `retained` propagation, `activeSlot == 1 and activeMigrationState == "copying"` guard in `saveNow`, and prevented `getSlotIndexFor` from clearing `sessionEnded`.
- **`1c002e9` (`LegacyMigrationService.luau`, `SaveDataService.luau`, `TitleMenuController.luau`)**:
  - Fixed `LegacyMigrationService` `addMarker` `UpdateAsync` to return `nil` (no-op cancel) on mismatch/conflict instead of writing `current`, added `fresh` (`UseCache = false`) to `readLegacy`, and non-writing `nil` aborts in `acquireLegacyLock`/`releaseLegacyLock`.
  - Updated `TitleMenuController.luau` and `SaveDataService.luau` so slot 1 while `"copying"` displays `"Finishing your city upgrade"` (blocking Load/Create/Delete) and removed redundant second `migratePlayer` call in `getSlotIndexFor`.
  - **Stage 2.3 marker order & manual cleanup**: Pre-`300e743` (`86c0333`–`bf49803`) wrote `.migration` before verification; `300e743`/`6983ca3`/`f65f8be` + `1c002e9` enforce markerless-from-staging -> verify -> conditional `UpdateAsync` marker -> verify. No live/Studio run occurred from this workspace, so no marked-but-unverified production data is known; manual non-destructive inspection & cleanup runbook (no auto-repair) is recorded in `PUBLISHING.md` & `SLOT_MIGRATION_PLAN.md`.
  - **Stage 2.4 selective stash review (`stash@{0}`)**: Verified all 6 approved items are landed (`SaveDataService.luau` lease retention after failed host-leave save, `init.server.luau` `SelectCitySlot` in `READ_ONLY_AFTER_HOST_LEAVE` + single `RequestSaveStatus` binding, `SlotStorageService.luau` index read-back verification + lease token check, `SaveDataService.luau` slot 1 migration tombstone preservation). Rejected `GetAsync`->`RemoveAsync` hunk stays excluded; `stash@{0}` remains unapplied.
  - **Stage 2.5 `retained` field**: Committed older validator (`fb4a487`/`64cc764`) inspected known fields and returned `value` unchanged (neither stripping nor rejecting `retained = true`). Current `SlotStorageCore` explicitly allows `retained == nil or retained == true`, rejects `false`/non-boolean, and preserves `retained` + `stagingKey` + `copyChecksum` on every rewrite (`mergeSummary`). Recorded in `SLOT_MIGRATION_PLAN.md` & `PUBLISHING.md`.
- **`51f6a13` (tests)**: Expanded `SlotDeletionCore.test.luau` (17 checks), `SlotMigrationCore.test.luau` (27 checks), and `SlotStorageCore.test.luau` (28 checks).
- **`7f93dda` (docs)**: Updated `TEST_PLAN.md` (new cases `SLOT-10`, `MIG-7`, all `"Not run"`), `SLOT_MIGRATION_PLAN.md`, `PUBLISHING.md`, `QUALITY_SCORECARD.md`. (`PHASE18_PROPOSAL.md` already committed in its own docs commit `d74b774`.)

#### CHECKPOINT 1 Report

**Commits landed since base `0356a9f` (`safety/slots-migration-tooling`)**:
- `a843ca9` docs: record Stage 0 orientation and Prompt A queue in PROGRESS.md
- `4bdee1c` build: commit Selene Roblox stdlib generated from locked API dump
- `f98185d` style: enforce LF line endings for Luau files to match stylua.toml
- `ba27d35` fix: type zoneOffset map in FacadeStyle for strict luau-analyze
- `38a841a` docs: record Stage 1 tooling verification and outputs in PROGRESS.md
- `b9a4988` fix: enforce fresh index reads, cloud fallback lock, and non-writing lease aborts
- `27d6263` fix: repair occupied slot loading, atomic New over tombstone, and delete safety
- `1c002e9` fix: enforce non-writing marker aborts, fresh legacy reads, and copying menu state
- `51f6a13` test: cover legacy mutation mid-migration, missing stage, key bounds, and tombstone replacement
- `7f93dda` docs: update slot/migration plans, test ledger, runbook, and scorecard for Stage 2

**Pasted tool output at CHECKPOINT 1**:
```text
rojo build default.project.json -o CitySimulator.rbxlx -> Built project to CitySimulator.rbxlx (exit 0)
.tools/stylua.exe --check src tests -> exit 0
.tools/selene.exe --display-style quiet src -> 0 errors, 134 warnings, 0 parse errors
.tools/luau-analyze.exe (8 pure shared modules) -> exit 0
.tools/lune.exe run tests/*.test.luau:
  FacadeStyle.test.luau: 90 fixed facade mappings passed
  FirstCityRules.test.luau: 4/4 PASS
  InteriorRules.test.luau: 22 interior checks passed
  LargeBuildingRules.test.luau: 9 large-building rule checks passed
  SlotDeletionCore.test.luau: 17 pure deletion checks passed
  SlotMigrationCore.test.luau: 27 pure migration checks passed
  SlotStorageCore.test.luau: 28 pure slot checks passed
```

**Condition-to-Test Mapping Table (Stage 2.6)**:
| Condition | Proving Test (Lune) | Studio Integration |
|---|---|---|
| Delete crash after backup | `SlotDeletionCore.test.luau`: `interruption after backup leaves live city and retry completes` | `SLOT-7` (Not run) |
| Delete crash after tombstone (before index) | `SlotDeletionCore.test.luau`: `interruption after tombstone finishes index on retry` | `SLOT-7` (Not run) |
| Delete slot race (changed since backup) | `SlotDeletionCore.test.luau`: `slot race creates a newer verified backup before retry`, `newer backup is never overwritten by older data` | `SLOT-6` (Not run) |
| Repeated completed delete changes nothing | `SlotDeletionCore.test.luau`: `repeated delete resumes without changing the tombstone` | `SLOT-3` (Not run) |
| Lease expiry mid-delete | `SlotDeletionCore.test.luau`: `lease expiry mid-delete prevents tombstone` | `SLOT-4` (Not run) |
| Conditional restore (matching tombstone only) | `SlotDeletionCore.test.luau`: `restore accepts the matching tombstone`, `restore refuses a live slot`, `restore refuses a mismatched tombstone`, `restore refuses a corrupt backup` | `SLOT-8` (Not run) |
| New City over tombstone (atomic replace / concurrent restore cancel) | `SlotDeletionCore.test.luau`: `replaceTombstoneTransform atomically replaces matching tombstone`, `cancels if slot was restored concurrently`, `cancels on mismatched tombstone` | `SLOT-10` (Not run) |
| Backup & stage keys `<= 50` chars (16-digit UserId) | `SlotDeletionCore.test.luau`: `backupKey fits within 50 chars for 16-digit UserId`; `SlotStorageCore.test.luau`: `migrationStageKey fits within 50 chars for 16-digit UserId` | N/A (pure) |
| Deleting slot 1 preserves migration completion | `SlotDeletionCore.test.luau`: `deleting slot 1 requests preserving completed migration tombstone`; `SlotStorageCore.test.luau`: `delete preserves the retained staging reference` | `Retained staging` (Not run) |
| Migration crash points (stage write, stage read, copying index, slot write, read-back, before/after marker, complete index) | `SlotMigrationCore.test.luau`: `bad initial staging read`, `crash after verified stage write`, `mid-migration failure resumes from stage`, `crash after markerless verification`, `crash after marker write`, `index failure retries`, `crash after completed index retains staging` | `MIG-5` (Not run) |
| Corrupt or missing staging fails closed | `SlotMigrationCore.test.luau`: `corrupt stage fails closed during copying retry`, `missing staging during copying retry fails closed without rereading legacy` | `MIG-4` (Not run) |
| Markerless slot checksum conflict | `SlotMigrationCore.test.luau`: `markerless slot checksum conflict stops without overwrite` | `MIG-4` (Not run) |
| Legacy changing mid-migration (staging wins) | `SlotMigrationCore.test.luau`: `legacy changing mid-migration: staging wins and legacy is never reread` | `MIG-7` (Not run) |
| Double run & rejoin after complete | `SlotMigrationCore.test.luau`: `migration double-run recognizes the same copy`, `retry/rejoin after complete ignores stage and performs no write` | `MIG-3`, `MIG-6` (Not run) |
| Corrupt legacy never marked / untouched | `SlotMigrationCore.test.luau`: `corrupt legacy is preserved without slot write`, `migration never changes the legacy source` | `MIG-2` (Not run) |
| v1–v4 legacy sources | `SlotMigrationCore.test.luau`: `legacy v1..v4 copies and verifies` & `updates index only after copy verification` | `MIG-2` (Not run) |
| Failed load never writes | `SlotStorageCore.test.luau`: `failed load blocks all writes` | `SLOT-5` (Not run) |
| Slot 2 not writable while slot 1 is active | `SlotStorageCore.test.luau`: `write cannot target an inactive slot`, `write can target the successfully loaded slot` | `SLOT-1` (Not run) |
| Marker & `retained` flag survive autosave & index rewrites | `SlotMigrationCore.test.luau`: `migration marker survives autosave snapshot without aliasing`; `SlotStorageCore.test.luau`: `create/autosave/delete/restore preserves the retained staging reference` | `MIG-6` (Not run) |
| Slot 1 blocked while `"copying"` | `SlotStorageCore.test.luau`: `copying migration slot blocks new city` (+ server guards in `SaveDataService.luau:752,955` & UI in `TitleMenuController.luau:226` — Studio UI/server path **Not run**) | `MIG-4`, `MIG-7` (Not run) |

**Direct answers to CHECKPOINT 1 safety questions**:
1. **Does any path do `GetAsync` then `SetAsync`/`RemoveAsync` on the same key?**
   - **`RemoveAsync`**: None anywhere in `src/`.
   - **Delete & migration**: None; every write (backup, tombstone, New-over-tombstone replace, staging, markerless slot, conditional marker, index updates, leases) uses conditional `UpdateAsync`.
   - **Normal active-slot snapshot save (`SaveDataService.luau:833`)**: After loading the active slot via `getAsync(key)` under an acquired per-slot lease, `SaveDataService.saveNow` re-verifies lease ownership via `refreshLock()` (`UpdateAsync`) right before writing the full city snapshot with `cityStore:SetAsync(key, blob)`. There is no unguarded `GetAsync`->`SetAsync` read-modify-write and no `GetAsync`->`RemoveAsync`.
2. **Does any path read the legacy key more than once?**
   - **No.** `LegacyMigrationService.luau:132` (`cityStore:GetAsync(legacyKey, fresh)`) is invoked only at `SlotMigrationCore.luau:96` when `not resuming` (`migrationState` is neither `"copying"` nor `"complete"`). Once `"copying"` is recorded in the index, all retries resume exclusively from `stagingKey` (`legacyReads == 1`). Once `"complete"`, `migratePlayer` returns `"complete"` immediately before touching any lock or legacy key. (Only a crash before `"copying"` is persisted leaves no index state, starting a fresh attempt on the next login.)
3. **Does anything write the legacy key?**
   - **No.** Recursive search across `src/**/*.luau` confirms `legacyKey` (`u_<UserId>`) is passed only to `cityStore:GetAsync(legacyKey, fresh)` in `LegacyMigrationService.luau:132`. No `SetAsync`, `UpdateAsync`, or `RemoveAsync` targets the legacy key.

### Stage 3: Tower pilot and v5 saves (branch `safety/tower-pilot-v5` from Stage 2 tip `909fad6`)

#### 3.1 Why a v5 schema bump is truly required
- Phases 13/14 added optional top-level v4 fields (`megaProjects`, `megaNextId`, `landscaping`, `claimedGoals`).
- By contrast, committed v4 `SaveValidator.validate` (`bf49803`, `64cc764`) reconstructs each building via an explicit field whitelist (`id, x, z, zoneType, level, capacity, occupied, status, upgradeProgress, abandonmentProgress, landValue, operational, styleSeed`), which **strips** `largeBuilding` and would flatten a 2×2 tower to a 1×1 building while allowing zoned growth to overwrite its other 3 cells.
- Committed v4 `SaveValidator.migrate` explicitly rejects `version > 4` (`"Save schema 5 is newer than supported 4"`). Therefore, a lazy v5 bump is genuinely required so old v4 code fails closed (no hard stop).

#### 3.2–3.5 Verification, fixes, tests, and runbook
- **`17aaeb0` (`BuildingVisualFactory.luau`)**: Fixed `EntryFrame`, `EntryDoor`, and `OfficeSign` in `buildOfficeTower` to use `CFrame.lookAlong(..., faceDir)` (fixing 90°/270° rotation alignment) and terrain-relative `yBase + 2.65 - center.Y` for `OfficeSign`. Verified Part budget: 23 Parts `<= EXTERIOR_PART_BUDGET (24)`.
- Verified `ReleaseConfig.ENABLE_LARGE_BUILDINGS = false` (default OFF), footprint reservation in `buildingsByCell`/`GridService`/`ZoningService` blocking 1×1 growth, demolish refund returning all 4 cells to Commercial without removing zones, `ConstructionHistoryService.clear()` disabling undo/redo for large buildings, existing Commercial L5 job/occupancy reuse only, lazy v5 save, v4 rejection, and flag-OFF load refusal preserving tower saves without overwriting.
- **`5f08b8e` (`tests/SaveValidator.test.luau`, `tests/LargeBuildingRules.test.luau`)**: Added 23 production `SaveValidator` checks and expanded `LargeBuildingRules` to 14 checks (8 Lune suites / 225 checks total, all PASS).
- Added v5 rollback/backup runbook note to `PUBLISHING.md` and `TWR-1`/`TWR-2`/`TWR-3` (`"Not run"`) rows to `TEST_PLAN.md`.
- Pasted tool output:
```text
rojo build default.project.json -o CitySimulator.rbxlx -> Built project to CitySimulator.rbxlx (exit 0)
.tools/stylua.exe --check src tests -> exit 0
.tools/selene.exe --display-style quiet src/server/Services/BuildingVisualFactory.luau -> 0 errors, 0 warnings
.tools/lune.exe run tests/LargeBuildingRules.test.luau -> 14 large-building rule checks passed
.tools/lune.exe run tests/SaveValidator.test.luau -> 23 SaveValidator v1-v5 checks passed
(All 8 Lune suites: 225/225 checks PASS)
```

### Stage 4: Entering buildings

#### 4.1 Audit of enter/exit path
- **Prompt placement (`BuildingVisualFactory.luau`)**: Single-cell Residential & Commercial buildings place `Entrance` + `InteriorDoor` attachment (`0.2` studs outside door facing `faceDir`) + `EnterInteriorPrompt` (`F` / `ButtonX`, `MaxActivationDistance = 12`, `RequiresLineOfSight = true`, `ClickablePrompt = true`). Tower `office_tower_2x2` places `Entrance` + `InteriorDoor` (`0.22` studs outside facing `faceDir`) + `EnterInteriorPrompt` ONLY when `ReleaseConfig.ENABLE_TOWER_INTERIORS == true` (default OFF).
- **Entry/exit controls (`InteriorController.luau`, `GameplayModeController.luau`, `Keybinds.luau`, `InteriorRoom.luau`)**:
  - Entry: ProximityPrompt, `F` key (`interact`), gamepad `ButtonX`, and touch button `EnterBuilding` (`136×48` >= `44×44` px) near door.
  - Exit: Interior `Exit mat` (checked every 0.5s via `InteriorRules.onExitMat`), interior `ExitPrompt` (`F`/`ButtonX`), always-visible `Exit` button (`68×44` >= `44×44` px, `UIScale` removed so compact displays cannot shrink it), and `F` key (`InteriorController.tryInteract`).
  - Tower lift (flag-gated): `LiftPrompt` (`L` key / `ButtonY`, 1s cooldown, `<= 6` studs).
- **Camera & HUD**: Citizen mode uses custom 1st/3rd person camera (`V` toggles). Interior HUD uses `Theme` + `Components`, shows building name + `Floor <N>`, real stats (`Residents X / Y` or `Open/Closed · Jobs filled X / Y`), and `Exit`. Debug attributes (`ActiveInteriors`, `InteriorOccupants`, `InteriorParts`) are gated by `RunService:IsStudio()`.
- **Remote validation (`init.server.luau:1162-1181`, `InteriorService.luau`, `InteriorRules.luau`)**:
  - `EnterInterior`: rejects extra args (`select("#", ...) ~= 0`), non-string / empty / >128 char IDs, non-Citizen mode or seated in vehicle, inactive world, invalid/non-enterable zone or disabled tower flag, dead/anchored/seated character, `canReach` distance/frontage/NaN/inf bounds, already-inside, pending return, room/occupant caps, per-player token bucket (`3` burst, `2/s` refill).
  - `ExitInterior`: rejects extra args, per-player token bucket (separate from `EnterInterior`), permitted in `READ_ONLY_AFTER_HOST_LEAVE` & `GUEST_PLAYER_ACTIONS`.

#### 4.2–4.9 Fixes landed
- **`18807be`**: Added `ReleaseConfig.ENABLE_TOWER_INTERIORS = false`, gated tower `EnterInteriorPrompt`, wired tower lobby + floor-2 elevator with cap accounting (`upper` counts as 1 active room), fixed upper-floor `room.upper` leak on descend move failure, added explicit `Residential`/`Commercial` guard, snapshotted `sessions`/`pendingReturns` keys before mutation loops, triggered immediate host-leave evacuation even if `SaveDataService.PlayerRemoving` ran first, added Open/Closed status to office stats, and wired dynamic floor HUD + `InteriorNotice` + `lift` keybind.
- **`a11f2b0`**: Expanded `tests/InteriorRules.test.luau` to 25 passing checks (all 8 Lune suites / 228 checks PASS).

#### 4.10 Trap-Check List (Every Way a Player Could Get Stuck & Failsafe)
| Trap Scenario | Failsafe Implemented |
|---|---|
| Room generation throws an error mid-build | `pcall` around `InteriorRoom.build`; partial `Model` destroyed; player never teleported, remains outside with plain warning message. |
| Teleport into room throws or fails | `pcall(move, ...)` fails -> `finish(player, false)` cleans up session/room and returns player to exterior `returnCFrame` with `"Could not enter this building"`. |
| Teleport on tower lift fails (up or down) | `pcall(move, ...)` fails -> `finish(player, false)` destroys empty `room.upper` (`upstairs <= 0`) and returns player safely to exterior `returnCFrame`. |
| Player resets or dies while inside | `humanoid.Died` and `player.CharacterRemoving` call `finish(player, true)`, storing `pendingReturns[player]`; `CharacterAdded` and 0.5s retry loop teleport replacement character to exterior `returnCFrame`. |
| Exterior doorway is blocked on exit | `returnAt` probes `2.5, 4, 6` studs along outward door `LookVector` with collision overlap check, falling back to the player's exact pre-entry exterior `root.CFrame + Vector3.new(0, 0.5, 0)`. |
| Player switches mode (Citizen -> Manager / Drive / Fly) while inside | `GameplayModeService.setMode` calls `InteriorService.exit(player)` before switching mode. |
| Building demolished while occupied | `BuildingService.removeBuilding` invokes `beforeDemolish(id)` -> `evacuateBuilding(id)` BEFORE destroying the exterior model. |
| Interior room/floor/folder deleted or player clips >24 studs out of bounds | 0.5s watchdog verifies `folder.Parent`, `room.model.Parent`, `Floor`, `upper.Floor` (on floor 2), building existence, and `(root.Position - origin).Magnitude <= 24`; any violation immediately calls `finish(player, false)`. |
| Player walks onto exit mat or clicks Exit / presses F | `InteriorRules.onExitMat` (0.5s check), `ExitPrompt`, always-visible `Exit` button (44px min, no UIScale shrink), and `F` key all call `ExitInterior` (permitted even after host leave, separate rate-limit bucket from `EnterInterior`). |
| Host disconnects while guests are inside | `Players.PlayerRemoving` + 0.5s `sessionEnded()` check immediately call `evacuateAll()`, close entries, and show guests the session-end screen (`"The host left. Their city was saved."` / `"could not be saved."`) with `"Return to Menu"`. |
| Guest disconnects while inside | `Players.PlayerRemoving` calls `finish(player, false)`, clears `pendingReturns`, decrements `occupants`/`upstairs`, and destroys empty `upper`/`model`. |
| Server shuts down (`BindToClose`) | `BindToClose` sets `closed = true` and calls `InteriorService.evacuateAll()`. |
| Host switches Visual Quality to Low while rooms are occupied | `refreshQuality()` calls `InteriorService.evacuateAll()` before enforcing Low-tier caps (1 active / 4 occupants). |
| Save runs while player is inside | `SaveDataService.captureBlob()` stores zero interior state; rejoining spawns everyone outside. |

- Pasted tool output:
```text
rojo build default.project.json -o CitySimulator.rbxlx -> Built project to CitySimulator.rbxlx (exit 0)
.tools/stylua.exe --check src tests -> exit 0
.tools/selene.exe --display-style quiet src/server/Services/InteriorService.luau src/client/Controllers/InteriorController.luau src/server/Services/BuildingVisualFactory.luau src/shared/ReleaseConfig.luau -> 0 errors, 0 warnings
.tools/lune.exe run tests/InteriorRules.test.luau -> 25 interior checks passed
(All 8 Lune suites: 228/228 checks PASS)
```

### Stage 5: Remote, DataStore, and save-size review

#### 5.1 Remote audit & server cap hardening (`d8b33f9`, `b21319a`)
- Audited 100% of `src/shared/Remotes.luau`: **58 RemoteFunctions** (all 58 bound via `bindRF` with `rateOk` + `safeRemoteArgs` + session/owner/guest gates) and **11 RemoteEvents** (4 inbound with `rateOk` + `safeRemoteArgs`, 7 server-to-client only). Complete table published in `REMOTE_AUDIT.md`.
- **Gaps fixed (`d8b33f9`)**:
  - `RoadService.luau`: capped road waypoints `<= 32` and validated `GridUtil.inBounds` before `cellsFromWaypoints` (blocked 1B-cell OOM DoS vector).
  - `DistrictService.luau`: validated cell table entry types in `paintCells` (both erase & paint loops) before `math.floor`.
  - `MegaProjectService.luau`: added total mega-project cap `<= 24` alongside `MAX_ACTIVE = 12` (matching `SaveValidator`).
  - `src/server/init.server.luau`: added explicit parameter type checks across all remaining `bindRF` handlers (`PlaceUtilityLine`, `PlaceUtilityFacility`, `PlaceBusStop`, `CreateBusRoute`, `DeleteBusRoute`, `PlaceCivic`, `CreateDistrict`, `PaintDistrict`, `SetDistrictPolicies`, `SetActiveDistrict`, `PlaceAttraction`, `PlaceRegionalGate`, `SetWeather`, `SetGameplayMode`, `RequestNearestVehicle`, `QueryCitizen`).
- Confirmed client can NEVER set money, prices, population, or save data; confirmed server caps on Parts (`EXTERIOR_PART_BUDGET = 24`, bounded interiors 3/8 or Low 1/4, street furniture 120/180/60, `MAX_TREES = 2500`), vehicles (`MAX_ACTIVE_VEHICLES = 80`, `MAX_BUSES_PER_ROUTE = 4`, `MAX_CARS_PER_CITY = 6`, `MAX_PERSONAL_CARS = 2`), pedestrians (`PED_MAX_LOW/MED/HIGH = 15/40/55`), and mega-projects (`MAX_ACTIVE = 12`, total `<= 24`).

#### 5.2 DataStore safety (`a9936db`)
- Versioned stores (`CitySimulator_City_v1`, `CitySimulator_Lock_v1`, `CitySimulator_SlotIndex_v1`), retry with jittered backoff (`SaveDataService.withRetries`, `SlotStorageService.readIndexWithRetry`), `GetRequestBudgetForRequestType` checks across `SaveDataService`, `SlotStorageService`, and `LegacyMigrationService`, 4 MiB limit refusal + 87.5% warning (`SAVE_WARNING_BYTES = 3,670,016`; oversize writes refused before touching DataStore), and bounded `BindToClose` notifying connected players (`"Server updating — saving your city…"` → `"Server updating, your city is saved."` on success, or preserving last good save & retaining lease on failure).

#### 5.3 Studio-gated synthetic save-size harness
- Verified `tests/StudioSaveSizeHarness.server.luau` is strictly Studio-gated (`RunService:IsStudio()`), 100% in-memory (no DataStore writer), and computes total JSON bytes, % of 4 MiB, and per-section byte breakdown for Small/Medium/Large.
- Official Roblox Studio `HttpService:JSONEncode` run (`SIZE-1`): **Not run** (Studio required).
- In-memory Lune dry-run (`serde.encode("json", ...)` reference only, verifying harness validation passes with zero errors):
  - Small: `36,756` B (`0.88%`) | Medium: `231,802` B (`5.53%`) | Large: `626,940` B (`14.95%`: buildings 300,371 B, roads 110,125 B, zones 80,958 B, utilities 48,493 B, terrain 45,489 B, landscaping 40,343 B).
  - Large is well below 50% of 4 MiB -> **no compaction proposed or implemented**.

#### 5.4 `TextService` filtering audit
- Confirmed every player-typed text shown to others (`SetCityName`, `CreateDistrict`, `RenameDistrict`, `CreateBusRoute`, plus loaded legacy saves in `SaveDataService.filterStoredNames` and slot summaries in `SlotStorageService`/`LegacyMigrationService`) routes through `TextFilteringService.filterPublicName` (`pcall` around `TextService:FilterStringAsync` + `GetNonChatStringForBroadcastAsync`, fail-closed on new writes and safe generic fallback on loaded/legacy names).

#### 5.5 Docs & Final Tool Sweep (`b21319a`)
- Updated `REMOTE_AUDIT.md`, `PUBLISHING.md`, `TEST_PLAN.md`, `QUALITY_SCORECARD.md`.
- Final verification sweep at `b21319a`:
```text
rojo build default.project.json -o CitySimulator.rbxlx -> Built project to CitySimulator.rbxlx (exit 0)
.tools/stylua.exe --check src tests -> exit 0
.tools/selene.exe --display-style quiet src -> 0 errors, 134 warnings, 0 parse errors
.tools/luau-analyze.exe (8 pure shared modules) -> exit 0
.tools/lune.exe run tests/*.test.luau (8/8 suites, 228 checks):
  FacadeStyle.test.luau: 90 fixed facade mappings passed
  FirstCityRules.test.luau: 4/4 PASS
  InteriorRules.test.luau: 25 interior checks passed
  LargeBuildingRules.test.luau: 14 large-building rule checks passed
  SaveValidator.test.luau: 23 SaveValidator v1-v5 checks passed
  SlotDeletionCore.test.luau: 17 pure deletion checks passed
  SlotMigrationCore.test.luau: 27 pure migration checks passed
  SlotStorageCore.test.luau: 28 pure slot checks passed
```

---

PROMPT A COMPLETE (final code/docs commit: `b21319a`, branch `safety/tower-pilot-v5`)

## Low-risk polish queue


### A. UI tokens and components
- [x] A1. List every hard-coded size, color, radius, and font in the UI files (the "magic numbers"). Do not change anything yet.
- [x] A2. Add missing tokens to Theme.luau: spacing scale, type scale, radii, strokes, elevation, color roles (surface, surface-raised, accent, positive, warning, danger, text primary/secondary/disabled), animation timings.
- [ ] A3. Replace magic numbers with tokens, one file per commit.
- [x] A4. Components.luau: consistent states (idle, hover, pressed, disabled, selected) for buttons, toggles, tabs, and list rows; tween timing from tokens.
- [x] A5. Tooltips with name, cost, and description, plus a tap alternative for touch.
- [ ] A6. Empty and loading states for each panel.
- [ ] A7. Every button either works or is hidden. List any that do nothing and hide or fix them.

### B. Touch and accessibility
- [ ] B1. Find every touch target under 44x44 px and fix it.
- [ ] B2. Check safe areas and UIScale for phone, tablet, and desktop layouts; fix overlaps.
- [ ] B3. Honor reduced motion everywhere a tween or effect plays; remove flashing.
- [ ] B4. Check colorblind-safe palettes for overlays; fix any red/green-only distinctions.
- [ ] B5. Replace raw error strings or internal names shown to players with plain language.
- [x] B6. Gamepad: report what works; mark unsupported items clearly in Settings and PUBLISHING.md.

### C. First-10-minutes tuning (config only)
- [x] C1. Estimate seconds to first road, zone, utilities, building, and first 100 population from the real config values.
- [x] C2. Propose tuned values so the first building appears in about 60-90 seconds of correct play. Show a table (old, new, reason).
- [ ] C3. Apply the values in config only. Do not touch economy code. If a fix needs a new money source, mark it BLOCKED.
- [x] C4. Review GoalConfig wording and spacing so there is always a visible next goal.
- [x] C5. Write an observer sheet for watching a new player on a phone.

### D. Tooling cleanups (only if tools are already installed; otherwise skip to E)
- [x] D1. Run `stylua --check`; commit formatting alone.
- [ ] D2. Run `selene src`; fix real errors, justify any suppressions inline.
- [ ] D3. Run `luau-analyze` on shared, server, client; list bugs separately from style fixes. Fix only bugs in allowed scope; report the rest.

### E. Documentation
- [x] E1. Make README.md's phase list accurate and remove stale headers.
- [x] E2. Update TEST_PLAN.md with the UI, touch, accessibility, and first-10-minutes cases, all "Not run."
- [x] E3. Write UI_STYLE_GUIDE.md from the final tokens and components.
- [x] E4. Update QUALITY_SCORECARD.md using only what was verified.
- [x] E5. Update ASSETS_NEEDED.md (icons, sounds, thumbnails, with licensing notes).
- [x] E6. Draft store-page copy (title options, short and long description, tags), icon and thumbnail art briefs, and a trailer storyboard. No fake asset IDs. Use an original title, not a name from another game.
- [x] E7. Add a "v1.1 ideas" list to RELEASE_NOTES.md; do not build any of it.
### Status by step

| Step | Status | Evidence or remaining work |
|---|---|---|
| A1 | Done | UI_LITERAL_AUDIT.md records 473 candidate lines, including existing tokens, to review for literal sizes, fonts and colors. |
| A2 | Done | Existing scales and roles stay in Theme. Tooltip width and timing are now named tokens. |
| A3 | Partial | Components, Notify and ConstructionDock use tokens for the changed controls. Other inventory rows remain. |
| A4 | Done locally | Shared buttons track pointer state across press and release. Runtime states are Not run. |
| A5 | Done locally | Tray Help uses the selected tool title, cost and hint. Runtime is Not run. |
| A6 | Partial | History placeholder is clearer. Full panel-by-panel confirmation remains. |
| A7 | Not run | End-to-end action audit requires the Studio interaction matrix. |
| B1–B2 | Partial | New tray actions use 44 px sizing and the current safe-area HUD. Whole-HUD size and fit still need the device matrix. |
| B3 | Partial | Removed balance flashes. The existing motion gates remain. Full runtime effect coverage is Not run. |
| B4 | Partial | Valid/invalid placement previews now use blue/orange. Broader overlay distinction and text legends remain Not run. |
| B5 | Partial | The chart placeholder and two goals use plain language. Full error inventory remains. |
| B6 | Done for documentation | Settings and PUBLISHING.md already describe supported controls and mouse/touch-only grid actions. Runtime is Not run. |
| C1–C2, C4–C5 | Done locally | FIRST_CITY_OBSERVER.md records the estimates and tuning table. Goal wording revised, phone observation pending. |
| C3 | Skipped | No numeric config change. Existing five-second tick can meet the target after players place a valid adjacent lot. |
| D1 | Passed | StyLua exit 0. No formatting-only commit was needed. |
| D2 | Blocked after rerun | Selene exit 1 on warning policy. Zero errors and parse errors. Warning cleanup remains incomplete. |
| D3 | Blocked | Standalone Luau analyzer exits 1 in all three source trees. The output starts with unsupported Roblox instance-based require paths. Full logs retained locally. |
| E1–E7 | Done | Release, README, accessibility, test matrix, design guide, scorecard, licensing, listing and trailer docs updated. |

### Out of scope for this queue

README previously still asked the user to pick an emergency-bond design. The current branch already includes it in 707c206. The disposable ECO-1 test remains Not run. Any safety review of that implementation belongs to the existing save and economy workstream. Full console-style grid controls and gesture changes require input-controller work beyond the named UI files.

### Tool output observed

    Building project 'CitySimulator'
    Built project to CitySimulator.rbxlx
    9 local test suites passed.
    icon.png: 512 × 512 PNG.
    thumbnail.png: 1920 × 1080 PNG.
    StyLua 0
    Selene 1
    Results:
    0 errors
    126 warnings
    0 parse errors
    shared exit 1
    ./src/shared/BuildingDefs.luau(8,16): TypeError: Unknown require: unsupported path
    server exit 1
    ./src/server/init.server.luau(17,17): TypeError: Unknown require: unsupported path
    client exit 1
    ./src/client/Controllers/CameraController.luau(10,18): TypeError: Unknown require: unsupported path

Full local output lives in .tools/polish/. Studio, real-device checks and the live service integrations are Not run.

### Commit list
42960b5 docs: inventory UI styling literals
6862e0c refactor: define tooltip design tokens
9d25ba1 fix: keep component hover state in sync
c76291f feat: expose selected construction tool help on tap
06e83c3 fix: let wrapped notifications grow vertically
e2c4b8b fix: keep treasury text steady when funds change
4fe2ae3 copy: make city goal requirements easier to read
4f3b697 docs: record current project phases and bond check
1ba27ce docs: add desktop and phone UI verification cases
0efcf11 docs: describe construction help and notifications
272cee5 docs: record locally verified polish evidence
3a70033 docs: record licensing and asset handoff
4923c0d docs: draft listing options and trailer shots
d39814b docs: record UI changes and a future accessibility idea
8092130 docs: record phone observation and tuning decision
34ce4bf fix: distinguish placement preview states with blue and orange
89020b8 fix: preserve disabled and selected button colors
