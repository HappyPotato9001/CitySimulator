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
- [ ] 2.1 Audit & harden slot delete (verified backup with <=50-char unique key per attempt, pure non-yielding conditional `UpdateAsync` tombstone, retry once on change, lease holder only, fresh reads `UseCache = false`, resumable & idempotent repeat, no purge, conditional restore only into matching tombstone, deleting slot 1 never re-triggers migration; fix blocker bugs in `SaveDataService.luau` occupied-slot `Load` and `New` over tombstone).
- [ ] 2.2 Audit & harden staged migration (read legacy once, normalize, checksum, deterministic staging key + verify, index `"copying"`, markerless slot copy from staging + verify, conditional marker via `UpdateAsync` returning `nil` on mismatch + verify, index `"complete"` with `retained = true`, staging retained, retry resumes from staging without rereading legacy, missing/corrupt staging fails closed, markerless checksum check/conflict, slot 1 blocked from load/autosave while `"copying"` with menu text `"Finishing your city upgrade"`, legacy untouched, marker survives autosave, complete+staging present = no resume/rewrite).
- [ ] 2.3 Confirm marker order fix in a new commit; document whether marked-but-unverified data could exist in a real DataStore and provide manual cleanup procedure (no auto-repair).
- [ ] 2.4 Verify selective stash review (`stash@{0}`): confirm all 6 approved items are landed and bad `GetAsync` -> `RemoveAsync` stays excluded.
- [ ] 2.5 Verify optional `retained` field per Decision 3; verify/document whether the committed index validator strips or rejects it and record in runbook.
- [ ] 2.6 Expand interleaving mock DataStore tests covering every required delete & migration crash point, corrupt staging, legacy changing mid-migration (staging wins), double run, corrupt legacy never marked, v1-v4 sources, failed load never writes, slot 2 not writable while slot 1 active, lease expiry mid-delete, marker & `retained` surviving autosave/index rewrites, slot 1 blocked while `"copying"`, delete repeat idempotency, New over tombstone.
- [ ] 2.7 Update `TEST_PLAN.md` (new cases `"Not run"`), `SLOT_MIGRATION_PLAN.md`, `PUBLISHING.md` runbook (conflict state, retained staging copies list/verify, manual restore, player-data deletion covering legacy/slot/backups/retained staging), `QUALITY_SCORECARD.md`; verify `PHASE18_PROPOSAL.md` in its own docs commit.
- [ ] CHECKPOINT 1: Write report into `PROGRESS.md` (commit list, pasted tool outputs, condition-to-test mapping table, direct answers to the 3 safety questions).

### Stage 3: Tower pilot and v5 saves (new branch from Stage 2 result)
- [ ] 3.1 Verify how Phases 13/14 added optional v4 fields and prove why v5 bump is required (old v4 strips `largeBuilding` via field whitelist and rejects `schemaVersion > 4`).
- [ ] 3.2 Verify/harden `office_tower_2x2` behind `ReleaseConfig.ENABLE_LARGE_BUILDINGS = false`, footprint cell reservation blocking 1x1 zoned growth, demolish refund returning cells to Commercial.
- [ ] 3.3 Verify/harden save per Decision 4 (anchor, templateId, rotation only; lazy v5; old v4 rejects v5; flag OFF preserves towers and never autosaves without them).
- [ ] 3.4 Verify existing commercial job/occupancy reuse only, undo/redo cleanly disabled for large buildings, procedural visuals within Part budgets/quality tiers with stable seeds.
- [ ] 3.5 Land & expand tests (`tests/SaveValidator.test.luau`, `tests/LargeBuildingRules.test.luau`) covering all Stage 3.5 cases; add v5 rollback/backup note to `PUBLISHING.md`.

### Stage 4: Entering buildings (character walks into buildings)
- [ ] 4.1 Audit current enter/exit path (prompt placement, teleport, camera, controls, failsafes, remote validation) and record it.
- [ ] 4.2 Verify/harden entry (ProximityPrompt, F key, 44x44 px touch button near door) and exit (exit pad, always-visible Exit button, key).
- [ ] 4.3 Verify/harden server validation on every entry/exit remote (type, range, NaN/inf, building exists & enterable, distance to door, not already inside, per-player rate limit).
- [ ] 4.4 Verify/harden no-trap failsafes (return to exterior door on error, cleanup, mode change, respawn, death, disconnect; failed entry leaves player outside with plain message).
- [ ] 4.5 Verify/harden deterministic interiors from seed and type (residential, shop, office; tower lobby with elevator to instanced floors behind default-OFF flag) with bounded Part counts; fix upper-floor lift cleanup bug.
- [ ] 4.6 Enforce Decision 5 hard caps (3 active interiors/server, 8 occupants each; Low tier 1/4; cap hit = `"too busy"`, stay outside; clean up when empty).
- [ ] 4.7 Verify real data only in interiors (jobs, filled jobs, open/closed, occupancy).
- [ ] 4.8 Verify multiplayer rules (demolish evacuates first; host leave evacuates + guest session-end screen with save outcome and Return to Menu; shutdown evacuates; saves write no interior state).
- [ ] 4.9 Verify Interior HUD (name, floor, Exit) using Theme tokens and Studio-only counters (`RunService:IsStudio()`).
- [ ] 4.10 Add/expand tests, update `TEST_PLAN.md` (all `"Not run"`), and write full trap-check list.

### Stage 5: Remote, DataStore, and save-size review
- [ ] 5.1 Build complete Remote Audit Table for EVERY RemoteEvent/RemoteFunction (type, range, NaN/inf, bounds, permission, rate limit); fix gaps in small commits; confirm client can never set money/prices/population/save data; confirm server caps on Parts, vehicles, pedestrians, mega-projects.
- [ ] 5.2 Audit & harden DataStore safety (versioned keys, retry with backoff, budget checks, size warning before 4 MB with oversize write never replacing last good save, `BindToClose` finishing in time, graceful `"server updating, your city is saved"` shutdown notice).
- [ ] 5.3 Audit Studio-gated synthetic save-size harness (in memory, never saved, small/medium/large with per-section byte breakdown; note Studio run `"Not run"`; do not implement compaction).
- [ ] 5.4 Confirm all player-typed text shown to others is `TextService`-filtered with `pcall` and a safe fallback.
- [ ] 5.5 Update `PUBLISHING.md` emergency runbook, `TEST_PLAN.md`, `QUALITY_SCORECARD.md`.

### Final Report (Prompt A)
- [ ] Write Final Report and append `"PROMPT A COMPLETE"` + final commit hash to `PROGRESS.md`.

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
