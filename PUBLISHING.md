# Roblox publishing checklist

## Build the place file

The [release folder](release/LISTING.md) includes an original icon, cover thumbnail, and draft description under the working title City Foundry. Run `pwsh -File release/Test-Release.ps1` to compile the source, run the local suites, rebuild the place, and verify the listing PNGs.

From this folder, run:

```powershell
rojo build default.project.json -o CitySimulator.rbxlx
```

Open `CitySimulator.rbxlx` in Roblox Studio and publish it to the intended Roblox experience. Rebuild the place file after changing source files.

## Public lobby and private cities

Publish the rebuilt file as the **start place** of the intended experience. The lobby and the reserved city use that same place ID. With `ENABLE_PUBLIC_LOBBY = true`, a public join opens the lobby. Solo players get individual reserved city servers. Members of a co-op party travel together, and the party host chooses a city slot even if a guest arrives first. Guests can refresh the slot menu to take over if the host has been absent for 30 seconds. Roblox can open more than one public lobby instance as players join.

Normal Studio runs open the city directly. To preview the lobby screen and queue countdown in a local test copy, enable `ENABLE_STUDIO_LOBBY_PREVIEW` in `src/shared/ReleaseConfig.luau` and rebuild. Use a **published private test experience** for the actual teleport and save/rejoin checks in [TEST_PLAN.md](TEST_PLAN.md#public-lobby-and-private-city-servers). The routing switch `ENABLE_PUBLIC_LOBBY = false` restores the direct-city entry path.

## Before making the experience public

1. Publish the experience to Roblox. Live Roblox servers can use DataStores; **Enable Studio Access to API Services** is only needed when Studio playtests should use cloud APIs.
2. Test saves in a separate test experience. Studio and live servers share the same DataStores when this toggle is enabled, so do not enable it on a live experience while testing.
3. Set the experience name, description, icon, thumbnail, supported devices, and max players in Creator Dashboard.
4. Test with **Start Server** and at least two clients. Confirm the first player becomes host in Studio and the second joins the shared city. Guests default to view-only, and the host can allow building. When the host leaves, the server attempts a save and ends the session. Rejoin in a new server to confirm the host's city loads. Test designated party-host ownership separately through the lobby in the published private test experience.
5. Build roads, zones, utilities, and services; save; stop the server; start another server and verify the city restores.
6. Check server and client Output for `[Server]` / `[Client]` errors and warnings. Confirm the loading overlay clears and the HUD appears on desktop and mobile.
7. Test on a separate test experience before enabling public access. DataStore names are shared by every server in the experience, so avoid testing destructive save changes on live player data.
8. Follow the full [Phase 17 manual test checklist](PHASE17.md#studio-manual-test-checklist), including remote validation, flight controls, tutorial gating, and the growth explanation panel. Confirm city, district, and transit route labels are filtered, including when loading an existing save.

## Rollout and emergency runbook

1. Keep the production experience private while completing a separate published test experience. Do not enable Studio API access against production player data for destructive tests.
2. Record the exact Rojo build/commit, test results, DataStore names, and the owner account used for the release candidate. Back up or export any test data you need before schema work.
3. Release to a small, controlled audience first. Watch server/client errors, save status, lock contention, save-size warnings, and player reports before expanding access.
4. If players report missing cities or saves fail: set the experience private or disable joins in Creator Dashboard, stop further releases, and do not run a reset/migration against live keys. Preserve the last good DataStore values and server logs; investigate in the test experience.
5. If the current release is unstable, restore the last known-good place version through Creator Dashboard version history. Reopen access only after a new test-experience save/rejoin and multiplayer pass succeeds.
6. If a remote exploit or unsafe content is suspected, close the experience first, then patch and verify the server-side path. Do not rely on client UI hiding or a client-only toggle.

### Slot delete and migration recovery

- **Delete interrupted before tombstone:** the slot still contains the city. Retry deletion; it creates and verifies a fresh unique backup. Never overwrite a backup key or remove the legacy `u_<UserId>` value.
- **Delete interrupted after tombstone:** retry the delete/index step. The server verifies the tombstone's backup before making the slot index empty. If the tombstone or backup fails verification, leave both untouched and stop.
- **Manual restore:** restore only if the destination slot still contains the exact tombstone. Use a conditional `UpdateAsync` that returns the verified backup only for that tombstone and returns nil for every other value. Verify the restored payload before updating the slot summary. Never overwrite a city created after deletion.
- **Migration `copying` state:** slot 1 is blocked. Retry only from the recorded deterministic staging key and recorded checksum/size. Missing/corrupt stage or a markerless slot mismatch is a conflict: preserve legacy, stage, index, and slot values; do not auto-repair or reread legacy.
- **Orphan stage key:** a crash before the index entered `copying` may leave a stage with no index reference. Do not automatically delete it. Record the user id, key, checksum/size, and test experience; remove manually only after proving no index references it.
- **Manual cleanup for pre-`300e743` marked-but-unverified data (no auto-repair):** The older marker-first migration implementation (`86c0333`–`bf49803`) wrote the `migration` marker before read-back verification. No Studio or live run has occurred from this workspace, so no marked-but-unverified production DataStore value is known; if test data from that earlier build exists in a private experience: (1) take all servers for that `UserId` offline, (2) read `u_<UserId>` (legacy), `u_<UserId>_s1`, and `CitySimulator_SlotIndex_v1 / u_<UserId>` with `UseCache = false`, (3) copy raw values into an offline recovery log, (4) strip `.migration` from a local copy of `u_<UserId>_s1` and compare its canonical checksum (`SlotDataIntegrity.fingerprint`) against a validated local copy of `u_<UserId>`, (5) only after human confirmation that both match (or choosing the verified version explicitly), restore via conditional `UpdateAsync` and preserve both original snapshots. Never auto-repair in game code and never delete `u_<UserId>`.

## Content maturity questionnaire notes

Answer the Creator Dashboard questionnaire from the actual published build. Review violence/disasters and emergency scenarios, user-generated text (city, district, and bus-route names are filtered fail-closed through Roblox `TextService`, including names restored from legacy saves), social/co-op interactions (shared host city with guests view-only by default), simulated gambling/purchases if ever added (currently none; `ENABLE_MONETIZATION = false`), and any user data or external links (currently none). Re-answer after any content or monetization change; do not infer answers from the game's city-builder genre alone.

## Privacy and data storage notes

The experience stores only gameplay city state, per-user slot metadata, and server-lease records in Roblox DataStores keyed by Roblox `UserId` — no external servers, third-party SDKs, or monetization/ProcessReceipt hooks exist:

- **`CitySimulator_City_v1`:**
  - `u_<UserId>_s<1..3>` — active player city slots. Ordinary cities, including local goods and district policies, use v4. An active 2×2 office tower uses v5. Rail data uses v6. Interior and presentation state are transient.
  - `u_<UserId>` — legacy single-city key, **read-only** during migration and never overwritten or deleted by game code.
  - `u_<UserId>_s<1..3>_stage_<checksum8>_<sourceChecksum8>` — **retained migration staging copy** written once during legacy migration and preserved until manual maintenance or an official deletion request.
  - `u_<UserId>_s<1..3>_b<timeHex>_<attemptHex>_<checksum8>[_<token4>]` — **deleted-slot recovery backup** written and verified before any slot tombstone and retained for at least 30 days (never auto-purged).
- **`CitySimulator_SlotIndex_v1`:** `u_<UserId>` — lightweight 3-slot summaries (filtered city name, population, save timestamp, schema/app versions, migration retention metadata).
- **`CitySimulator_Lock_v1`:** `u_<UserId>` and `u_<UserId>_s<1..3>` — transient server session leases (`LOCK_TTL_SECONDS = 90`s).
- **Analytics (`ReleaseAnalytics.luau`):** Disabled by default (`ReleaseConfig.ENABLE_ANALYTICS = false`). Even if enabled later, it logs only coarse onboarding/server-error counters stamped with `ReleaseConfig.VERSION` and records zero personal data, zero player-authored text, and zero save/DataStore payloads.
- **Right-to-erasure / player-data deletion requests:** Inventory and clear **all** key families for the target `UserId` across all three DataStores (legacy `u_<UserId>`, slots `u_<UserId>_s1..3`, all deleted-slot backups `*_b*`, all retained or orphan staging copies `*_stage_*`, slot index `u_<UserId>`, and locks) BEFORE removing the `CitySimulator_SlotIndex_v1` entry that indexes staging keys.

## Current release blockers

The `1.0.0` candidate is **ready to upload as a private test experience**. Production kill-switches stay off (`analytics` / `monetization` / `external assets` / `large buildings` / Studio harnesses), public lobby stays on, and licensed sound/icon slots remain empty (silent / glyph fallbacks — no invented asset IDs). Re-run `pwsh -File release/Test-Release.ps1` after source changes; it compiles `src/`, runs all Lune suites, rebuilds `CitySimulator.rbxlx`, and checks listing PNG sizes.

- **Private test publish: Go.** Upload `CitySimulator.rbxlx` to a **new private** experience and keep joins Private.
- **Public launch: No-Go until Studio matrix passes.** Run the ordered 9-step Studio test sequence in [TEST_PLAN.md](TEST_PLAN.md#ordered-rc-studio-test-sequence-run-in-this-exact-order--all-not-run) first:
  1. Slot and migration tests (`SLOT-1`..`SLOT-10`, `MIG-1`..`MIG-7`, `DS-1`, `TEXT-1`, `REM-1`) against disposable accounts, confirming legacy keys remain unchanged.
  2. Tower save/load with `ENABLE_LARGE_BUILDINGS` on and off (`TWR-1`..`TWR-3`).
  3. Entering buildings across desktop, mobile emulator, and two clients (`Single-cell interiors (Phase 18)`).
  4. Host leave with successful and failed final saves, evacuation, session-end modal, and Return to Menu teleport (`MP-1`..`MP-3`, `SLOT-9`).
  5. DataStore outage / failure safety and Studio temporary-slot fallback (`DS-2`, `DS-3`, `SLOT-5`).
  6. HUD flag (`ENABLE_HUD_LAYOUT`) on and off (`HUD-1`).
  7. Real phone safe areas, touch targets, two-finger pan, and first-run mobile Low quality default (`MOB-1`..`MOB-3`).
  8. MicroProfiler captures at Small, Medium, and Large city sizes plus Studio `SIZE-1` (`PERF-1`..`PERF-3`, `SIZE-1`).
  9. Watching one uncoached new player using [FIRST_CITY_OBSERVER.md](FIRST_CITY_OBSERVER.md) (`First ten minutes`).
  10. Select and clear an original public title, listing art, and optional licensed UI sound assets (`ASSETS_NEEDED.md`); choose an option from [ECONOMY_RECOVERY_PROPOSAL.md](ECONOMY_RECOVERY_PROPOSAL.md) if broke-state recovery is desired before launch.
- The server currently refuses saves at the 4,194,304-byte per-key limit and warns at 87.5%; compaction/chunking is not implemented (and not needed at 14.95% Large-city utilization). Review the [Roblox DataStore limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits).
- Source version is `1.0.0`; publish only to a private test experience until all ordered Studio checks pass. No public release has been made from this workspace.

## Creator Dashboard checklist

- [ ] Choose a cleared original experience title; `City Simulator` is a working folder/project label only (draft working title `City Foundry` in `release/LISTING.md`).
- [ ] Add original description, icon, thumbnails, and tags (`release/LISTING.md` / `ASSETS_NEEDED.md`); upload licensed UI audio IDs to `FeedbackSounds.luau` if UI audio is desired.
- [ ] Set max players only after host/guest and performance tests; current world model allows one active host city per server.
- [ ] Select supported devices only after desktop, mobile emulator, and real-phone tests pass; keep Gamepad marked partial until virtual-cursor grid targeting exists.
- [ ] Complete the content maturity questionnaire based on actual gameplay and user-generated text features.
- [ ] Review privacy/data disclosures matching the **Privacy and data storage notes** above (including retained migration staging copies, 30-day deleted-slot backups, and default-OFF `ReleaseAnalytics`).
- [ ] Enable API Services only in a separate published test experience for DataStore tests; keep production experience private until the test-experience rollout passes.
- [ ] Set private-server access and pricing only after visiting/co-op behavior is tested (`ENABLE_MONETIZATION = false`).
- [ ] Review accessibility, text readability, color contrast, reduced motion, and community-standard compliance on supported screen sizes.

## Release limitations

- Each server has one active shared city session; the host selects one of three personal city slots from the title menu. Guests join the host's active city.
- DataStore persistence requires a published experience. Studio without API access uses an in-memory fallback that does not persist after the server stops.
- When Studio DataStore access fails, the title menu falls back to temporary in-memory slot summaries and displays a notice. Use a separate published test experience with API Services enabled to test persistent saves.
- The source build can be verified with Rojo, but final multiplayer, device, and DataStore behavior must be tested in Roblox Studio.
- If the host's final save fails while leaving, the server preserves the last successful save, freezes the current session, and leaves the slot lease to expire normally so another server cannot immediately load stale data. Changes since that last save may be lost; verify the host-leave test in Studio.

## Verification and next blockers

- Use [TEST_PLAN.md](TEST_PLAN.md) for the ordered 9-step RC Studio sequence and its **Not run** results ledger.
- The slot storage, menu, and legacy-copy implementation is in [SLOT_MIGRATION_PLAN.md](SLOT_MIGRATION_PLAN.md). It has not yet been tested in a published Roblox test experience.
- Large-city measurement and compaction gates are in [SAVE_SIZE_PLAN.md](SAVE_SIZE_PLAN.md). The Lune dry-run measured Large at `626,922` B (`14.95%` of 4 MiB); Studio `HttpService:JSONEncode` (`SIZE-1`) remains **Not run** and compaction is not implemented.
- Tool versions and approved-source digests are recorded in [TOOLING_LOOKUP.md](TOOLING_LOOKUP.md). The approved tool binaries are installed locally under the ignored `.tools/` folder; they are not bundled into the Roblox place.



### Tower pilot (v5 saves) rollback runbook

- `ReleaseConfig.ENABLE_LARGE_BUILDINGS` defaults to `false`. Ordinary cities without a large building continue saving lazily at schema **v4**; only a save containing an `office_tower_2x2` writes schema **v5**.
- **Back up before enabling the flag:** Before turning `ENABLE_LARGE_BUILDINGS = true` in the test experience, export or back up any pre-v5 test slot you want to preserve.
- **Rollback after any v5 save requires the pre-v5 slot backup:** Older v4 server builds fail closed on schema v5 (`Save schema 5 is newer than supported 4`) instead of stripping `largeBuilding` and flattening the 2×2 tower into a 1×1 cell. If you roll back to a v4 build after saving a v5 city, restore the pre-v5 slot backup via conditional `UpdateAsync`.
- **Flag-OFF preservation on v5 builds:** Setting `ENABLE_LARGE_BUILDINGS = false` on a v5-aware build refuses loading any city containing a tower with a plain-language message, releases the lease, and never clears or autosaves over the slot, preserving all tower data intact.

### Rail (v6 saves) rollback runbook

- `ReleaseConfig.ENABLE_TRAINS` defaults to `false`. Ordinary cities without rail continue saving lazily at schema **v4** (or **v5** if they contain a 2×2 tower); only saves containing rail segments, stations, or lines write schema **v6**.
- **Back up before enabling the flag:** Before turning `ENABLE_TRAINS = true` in the test experience, export or back up any pre-v6 test slot you want to preserve.
- **Rollback after any v6 save requires the pre-v6 slot backup:** Older v4/v5 server builds fail closed on schema v6 (`Save schema 6 is newer than supported 4/5`) instead of stripping `rail`. If you roll back to a pre-v6 build after saving a v6 rail city, restore the pre-v6 slot backup via conditional `UpdateAsync`.
- **Flag-OFF preservation on v6 builds:** Setting `ENABLE_TRAINS = false` on a v6-aware build refuses loading any city containing rail data with a plain-language message, releases the lease, and never clears or autosaves over the slot, preserving all rail data intact.

### Phase 18 interior release gate

Before public release, run the [single-cell interior test matrix](TEST_PLAN.md#single-cell-interiors-phase-18), including emulator touch controls, gamepad, demolition evacuation, and the Normal/Low limits. Test host-leave Return to Menu in a private published experience. Studio cannot verify Roblox teleports. All interior runtime and release checks remain **Not run**.

### First-city release gate

Complete the [first ten minutes matrix](TEST_PLAN.md#first-ten-minutes) before public launch. Record a fresh desktop run, a phone emulator run, and an uncoached player run using the [observer sheet](FIRST_CITY_OBSERVER.md).

### Gamepad support status (Settings & listing)

Gamepad support is partial and clearly marked in Settings (`GamepadInfo`):
- **Supported:** Menu UI focus navigation, button activation, right-stick camera zoom/rotate, Citizen walking/driving, and `ButtonX` proximity prompts for interiors/vehicles.
- **Unsupported:** Virtual cursor grid tile placement, road dragging, and terrain brush sculpting (mouse/keyboard or touch required). Do not advertise full console/gamepad parity in Creator Dashboard until virtual-cursor grid targeting is implemented and tested in Studio.

## Retained migration staging copies

Step g is **retained, cleanup deferred**. The game leaves the original normalized migration snapshot in the city store after the slot index records completion. Rejoining, retrying, and autosaving ignore that snapshot. Gameplay never purges it.

1. Open the owner’s index row in CitySimulator_SlotIndex_v1 under u_<UserId>. For each completed migration record the slot, copyId, stagingKey, copyChecksum, copySizeBytes and optional retained flag. Missing means unknown. Older writers can drop the flag. Recompute SlotStorageCore.migrationStageKey(UserId, slot, copyId, copyChecksum) and compare the exact key name even if the flag is absent. Stop if identifiers are missing or disagree.
2. Read the stage at that exact key in CitySimulator_City_v1. Use SlotDataIntegrity.fingerprint on its value to compare canonical byte size and checksum to the index. Verify the owner, source version and destination marker. A played city can legitimately differ from the original snapshot. Verify the current slot loads, saves and rejoins in an isolated recovery copy. Preserve the current slot version and a record of the checks.
3. For manual maintenance only, take all writers for this owner offline, confirm the slot owner has verified the migration is healthy, re-read the complete index and confirm the same stage key, fingerprint and version. If anything changed or the key has another reference, stop. Only then may the operator remove that exact staging copy and verify absence before reopening. Keep the maintenance record. The legacy key u_<UserId> is separate and is never deleted by migration or staging maintenance.
4. A player-data deletion request is a separate process. Inventory the legacy city, every slot, deleted-slot backups, the index, and retained or orphan staging copies for that UserId. Reconcile the deterministic keys and owner-prefixed records before removing the index that locates them. Record completion through the operator’s deletion process.

The stage and marked slot each undergo a separate JSON size check below 4,194,304 bytes. Retention consumes another key. It adds zero bytes to the city blob and does not change the per-city warning or synthetic size measurement. Actual DataStore round trips remain outstanding.

## Building remake pilot

Keep ENABLE_BUILDING_REMAKE off until the Studio matrix in TEST_PLAN.md passes. Factory offices share the existing zoned-building interior lifecycle. Civic and attraction interiors require their own demolition and removal coverage before enabling entry.

## Single-cell entrance pilot

ENABLE_PILOT_ENTRANCES defaults off. The pilot reuses existing Parts and materials for residential, shop and office entrances. Studio appearance, frame time and entry checks are Not run. See WALKIN_BUILDINGS_DESIGN.md for the scale decision.
