# Quality and release scorecard

Ratings describe the source and automated evidence verified in this workspace (`0.2.0` RC closeout on `rc/closeout`), not a Roblox Studio certification. All Studio, live DataStore, multiplayer, real-device, and MicroProfiler tests remain **Not run**.

| Area | Score | Evidence and limits |
|---|---:|---|
| Code quality | 3/5 | StyLua `--check` exits 0; Selene reports 0 errors and 126 non-bug warnings (0 real bugs); `luau-analyze 0.748` passes cleanly on all 15 pure shared modules; all 8 Lune pure-logic suites pass. The 79 Roblox-API/require-dependent files cannot type-check standalone without Roblox engine defs, and Studio runtime tests remain **Not run**. |
| Tooling | 3/5 | Rojo 7.7.0 builds `CitySimulator.rbxlx` cleanly; StyLua 2.6.0, Selene 0.32.0 (+ offline `roblox.yml`), `luau-analyze` 0.748, and Lune 0.11.1 are repo-local in `.tools/` from checksum-verified official archives; no Wally manifest/dependency exists. |
| UI consistency | 3/5 | Shared `Theme` & `Components` tokens govern panels, touch hold tooltips, empty/loading states, `>= 44×44` touch targets, and zero no-op buttons (dead `LegacyToolHosts` removed; `ENABLE_HUD_LAYOUT = false` default); visual states and device sizes remain **Not run** in Studio. |
| World visuals | 3/5 | Procedural roads/buildings/vehicles with vehicle `Model` pooling, `StreetFurniture` & traffic quality-tier caps, cached window-glow culling, and default-OFF `FacadeStyle` LODs (`BUILDING_VARIANTS.md`); Studio MicroProfiler metrics remain **Not run**. |
| Accessibility | 2/5 | Colorblind-safe overlay palettes, reduced-motion flash suppression, `CoreUISafeInsets`, `>= 44×44` controls, two-finger touch pan, first-run mobile Low quality default (preserving existing saves), and Settings Gamepad disclosure exist in source; real-device/screen-reader checks remain **Not run**. |
| Security | 4/5 | Static audit & hardening cover all 69 remotes (58 RFs + 11 REs): recursive payload gate, centralized `worldGate` on all mutating remotes, owner-only default-deny, `RequestManualSave` 10s cooldown, `SetSimSpeed` readiness/session-ended guards, server caps, exclusive slot leases, and fail-closed `TextService` filtering (including legacy saves). Studio multiplayer/fuzz tests (`REM-1`) remain **Not run**. |
| Documentation | 4/5 | Release runbooks, privacy/data storage notes (retained staging copies + 30-day backups), remote audit, save-key inventory, economy recovery options (`ECONOMY_RECOVERY_PROPOSAL.md`), observer sheet, and ordered 9-step Studio test plan are current and aligned with code (`VERSION = "0.2.0"`). |
| Release readiness | 2/5 | All automated static, build, and pure-logic gates pass cleanly, all 7 experimental flags default `false`, and Lune save-size measurement shows Large at `14.95%` of 4 MiB; however, **zero** Roblox Studio, live DataStore, multiplayer, phone, or MicroProfiler tests have been executed (**No-Go for public launch** until hand-run Studio checks pass). |

Studio verification is tracked in `TEST_PLAN.md` and `release/LISTING.md`; every Studio row remains **Not run**. Verified local checks on `rc/closeout`:
- `git diff --check`: exit `0`.
- `rojo build default.project.json -o CitySimulator.rbxlx`: exit `0`.
- `.tools/stylua.exe --check src tests`: exit `0`.
- `.tools/selene.exe src`: **0 errors**, **126 warnings** (`roblox_manual_fromscale_or_fromoffset`: 62, `unused_variable`: 45, `shadowing`: 9, `deprecated`: 4, `empty_if`: 4, `manual_table_clone`: 2; 0 real bugs).
- `.tools/luau-analyze.exe`: **15/15** pure shared modules pass (exit `0`); **79** client/server/Roblox-shared files fail standalone only due to missing Roblox engine type definitions and Rojo require path mapping.
- **All 8 Lune suites pass (exit `0`):** `FacadeStyle` (90 mappings + 3 groups), `FirstCityRules` (5 groups including mobile Low default), `InteriorRules` (**25** checks), `LargeBuildingRules` (**14** checks), `SaveValidator` (**28** checks including `visualQuality` preservation), `SlotDeletionCore` (**17** checks), `SlotMigrationCore` (**27** checks), `SlotStorageCore` (**28** checks).
- **Lune synthetic save-size breakdown** (matching `tests/StudioSaveSizeHarness.server.luau`): Small `36,738` B (`0.88%`), Medium `231,784` B (`5.53%`), Large `626,922` B (`14.95%` of `4,194,304` B) — no compaction needed (`SIZE-1` in Studio remains **Not run**).
- Version `0.2.0` marks source RC verification only, not Roblox Studio release approval.

## Known issues

### Blockers (must resolve before public launch)

1. **Zero Roblox Studio runtime evidence:** All 9 ordered manual Studio steps in `TEST_PLAN.md` remain **Not run** — 3-slot DataStore persistence/isolation/delete/locks, legacy v1–v4 + corrupt migration, tower pilot v5 flag on/off, enterable buildings (desktop, mobile emulator, two clients), host-leave save/evacuation/teleport, DataStore outage fail-closed behavior, `ENABLE_HUD_LAYOUT` on/off, real phone soak, MicroProfiler captures across Small/Medium/Large cities (`SIZE-1`, `PERF-1..3`), and watching one uncoached new player.
2. **Public branding & store assets not finalized:** `City Simulator` is a provisional workspace label (draft working title `City Foundry` in `release/LISTING.md`); final title clearance, Creator Dashboard icons/thumbnails, and maturity/privacy disclosures must be completed before opening publicly (`ASSETS_NEEDED.md`, `PUBLISHING.md`).

### Should fix (recommended before or shortly after private test)

1. **Broke-with-no-assets dead-end state (design awaiting choice):** A player who spends down to `$0` with zero income and zero refundable assets cannot place roads or zones. Three server-authoritative recovery options are written in [ECONOMY_RECOVERY_PROPOSAL.md](ECONOMY_RECOVERY_PROPOSAL.md) (not implemented per Hard Stop; user to select an option).
2. **Empty UI sound slots:** `src/shared/FeedbackSounds.luau` intentionally holds empty `""` slots (zero invented `SoundId`s; `Feedback.luau` safely stays silent with zero errors), so toggling `"UI sounds: On"` in Settings or Help persists cleanly but produces no audible clicks until licensed audio assets are uploaded.
3. **Standalone `luau-analyze` coverage on Roblox-API scripts:** 79 of 94 files in `src/` cannot be type-checked offline by `luau-analyze 0.748` without Roblox engine definitions and Rojo sourcemap resolution; adding Roblox defs/sourcemap tooling would restore full-tree type diagnostics.
4. **`BindToClose` internal deadline guard during severe DataStore stalls:** `SaveDataService` caps waiting for an in-flight save at `BIND_TO_CLOSE_BUDGET = 8`s, after which `saveNow("shutdown")` runs up to 4 retries (`~3.5`s sleep + RPC latency) + `writeSlotSummary` (`~0.6`s sleep + RPC latency); under normal conditions this fits well under Roblox's 30s shutdown ceiling, but passing `deadline` into `saveNow("shutdown")` would harden extreme multi-second DataStore timeout edge cases.
5. **Deprecated `Enum.KeyCode.Unknown` references:** 4 Selene `deprecated` warnings in `Keybinds.luau` (3) and `KeybindEditor.luau` (1) use `Enum.KeyCode.Unknown` instead of `Enum.KeyCode.None` (still functional in Roblox).
6. **Non-core boot failure visibility:** Add an optional non-intrusive boot-health indicator if an optional server service fails to initialize during `safeInit`.

### Acceptable for this build (documented & intentionally deferred)

1. **All 7 optional/new feature flags default OFF (`false`):** `ENABLE_ANALYTICS`, `ENABLE_MONETIZATION`, `ENABLE_EXTERNAL_ASSET_LOADING`, `ENABLE_LARGE_BUILDINGS`, `ENABLE_FACADE_STYLES`, `ENABLE_TOWER_INTERIORS`, and `ENABLE_HUD_LAYOUT` all remain `false` in `ReleaseConfig.luau` until separately validated in Studio.
2. **Partial Gamepad support:** Menu navigation, right-stick camera, Citizen walking/driving, and `ButtonX` prompts work; virtual-cursor grid placement/road drag/terrain sculpt remain mouse/keyboard or touch only (explicitly disclosed in Settings and `PUBLISHING.md`).
3. **Retained migration staging copies & 30-day delete backups:** Intentionally kept in `CitySimulator_City_v1` without auto-purge (`PUBLISHING.md` documents manual cleanup and right-to-erasure key inventory).
4. **Selene non-bug style warnings (122 remaining outside `deprecated`):** 62 `roblox_manual_fromscale_or_fromoffset`, 45 `unused_variable`, 9 `shadowing`, 4 `empty_if` (comment-only), and 2 `manual_table_clone` — all audited, zero real bugs.
5. **Single shared host city per server & TTL-based session leases (`90`s):** Architectural baseline for `0.2.0`; if a host's final save fails on leave, the lease intentionally expires naturally rather than stealing early.
6. **Unused `SlotStorageCore.deletedKey` helper:** Retained in `SlotStorageCore.luau` (`SlotDeletionCore.backupKey` is the active <=50-char backup key generator); zero runtime impact.

## Ordered Studio checks before any public launch

Execute the 9-step ordered RC test sequence in [TEST_PLAN.md](TEST_PLAN.md#ordered-rc-studio-test-sequence-run-in-this-exact-order--all-not-run):
1. Slot and migration tests (`SLOT-1..10`, `MIG-1..7`, `DS-1`, `TEXT-1`, `REM-1`)
2. Tower save/load with `ENABLE_LARGE_BUILDINGS` on and off (`TWR-1..3`)
3. Entering buildings across desktop, mobile emulator, and two clients (`Single-cell interiors`)
4. Host leave (`MP-1..3`, `SLOT-9`)
5. DataStore outage (`DS-2`, `DS-3`, `SLOT-5`)
6. HUD flag (`ENABLE_HUD_LAYOUT`) on and off (`HUD-1`)
7. Real phone (`MOB-1..3`)
8. MicroProfiler captures at three city sizes (`PERF-1..3`, `SIZE-1`)
9. Watching one new player (`First ten minutes`, `FIRST_CITY_OBSERVER.md`)

### Phase 18 interior evidence

Single-cell residential and commercial interiors have bounded room generation, server-validated entry, and a persistent Exit control (`ENABLE_TOWER_INTERIORS = false` by default). Lune passed **25** pure checks (`tests/InteriorRules.test.luau`). Studio performance, touch/device handling, multiplayer evacuation, and Return to Menu remain **Not run**. See [PHASE18.md](PHASE18.md) for scope, capacity, estimated Parts, and remote validation.

### First-session evidence

Provisional source-only scores: first-minute clarity **3/5**, core loop **3/5**, feedback **3/5**, and progression **3/5**. Lune verifies guide conditions, the first-home rule, hint selection, common placement messages, and mobile first-run Low quality resolution (`tests/FirstCityRules.test.luau`). The first-home timing, one-handed touch controls, recovery outcomes, and uncoached play remain **Not run**. See [FIRST_CITY.md](FIRST_CITY.md).

## Low-risk polish evidence

The local release check rebuilt the place, validated both PNG sizes and ran nine Lune suites. Lint reported zero errors and zero parse errors. The Studio desktop, emulator, real-phone, gamepad and first-player checks remain **Not run**. Keep device and first-session scores provisional until those observations exist.

## Building remake verification

Lune verified 330 combinations for the detail kit's determinism, added-Part ceilings and flag-off behavior. Source comparison against d265883 showed identical catalog and core simulation files. Live simulation equivalence, geometry review and interior evacuation remain **Not run**.

## Single-cell entrance pilot

ENABLE_PILOT_ENTRANCES defaults off. The pilot reuses existing Parts and materials for residential, shop and office entrances. Studio appearance, frame time and entry checks are Not run. See WALKIN_BUILDINGS_DESIGN.md for the scale decision.
