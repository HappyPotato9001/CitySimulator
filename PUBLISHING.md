# Roblox publishing checklist

## Build the place file

The [release folder](release/LISTING.md) includes an original icon, cover thumbnail, and draft description under the working title City Foundry. Run `pwsh -File release/Test-Release.ps1` to compile the source, run the local suites, rebuild the place, and verify the listing PNGs.

From this folder, run:

```powershell
rojo build default.project.json -o CitySimulator.rbxlx
```

Open `CitySimulator.rbxlx` in Roblox Studio and publish it to the intended Roblox experience. Rebuild the place file after changing source files.

## Before making the experience public

1. Publish the experience to Roblox. Live Roblox servers can use DataStores; **Enable Studio Access to API Services** is only needed when Studio playtests should use cloud APIs.
2. Test saves in a separate test experience. Studio and live servers share the same DataStores when this toggle is enabled, so do not enable it on a live experience while testing.
3. Set the experience name, description, icon, thumbnail, supported devices, and max players in Creator Dashboard.
4. Test with **Start Server** and at least two clients. Confirm the first player becomes host and the second joins the shared city. Guests default to view-only; the host can explicitly allow building. When the host leaves, the host save is attempted and the shared session ends; no guest save is loaded into that world. Rejoin in a new server to confirm the host's city loads.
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

Answer the Creator Dashboard questionnaire from the actual published build. Review violence/disasters and emergency scenarios, user-generated text (city/district names are filtered through Roblox TextService), social/co-op interactions, simulated gambling/purchases if ever added, and any user data or external links. Re-answer after a content or monetization change; do not infer answers from the game's city-builder genre alone.

## Current release blockers

The local release pass built the place (`CitySimulator.rbxlx`), verified the four locked tools in `.tools/` with an offline repo-local `roblox.yml` (StyLua 0 diffs, Selene 0 errors / 126 warnings, `luau-analyze` clean on pure non-Roblox shared modules and `FacadeStyle`/`FirstCityRules` tests), audited all 69 remotes (58 RemoteFunctions + 11 RemoteEvents) and server caps, hardened DataStore budget/retry/graceful shutdown (`"Server updating, your city is saved."`), and passed 8 Lune pure-logic suites. Presentation polish additionally verified `>= 44` px touch targets, touch hold-reveal tooltips, two-finger touch camera pan during tool placement, colorblind-safe overlay ramps, reduced-motion flash suppression, `StudioPerfHarness` (`RunService:IsStudio()`), vehicle pooling & Low/Med/High LOD/capping, `Log` module Studio gating, removed dead `LegacyToolHosts`, and added default-OFF `ReleaseAnalytics` (`ENABLE_ANALYTICS = false`, zero personal/save data). An in-memory Lune dry-run of `tests/StudioSaveSizeHarness.server.luau` validated Small (36.8 KB / 0.88%), Medium (231.8 KB / 5.53%), and Large (626.9 KB / 14.95%) well below the 50% compaction threshold (compaction not implemented; Studio `HttpService:JSONEncode` `SIZE-1` remains **Not run**). Roblox Studio device, gamepad, live multiplayer, DataStore, MicroProfiler, and published listing verification remain **Not run**. The build has not been published.

- **Do not publish publicly yet.** Blockers are ordered by dependency:
  1. Run slot create/load/isolation, delete backup retention/recovery, locks, and failure safety in a separate published test experience.
  2. Test the legacy-copy integration against v1/v2/v3/v4/corrupt saves with disposable test accounts and verify the original legacy key is unchanged.
  3. Run the Studio-only size harness and record measured small/medium/large bytes. If large is over roughly half the cap, present compaction savings and migration impact before implementation; see [SAVE_SIZE_PLAN.md](SAVE_SIZE_PLAN.md).
  4. Complete separate-experience DataStore, host/guest, host-leave, shutdown, remote fuzz, and old-save tests in [TEST_PLAN.md](TEST_PLAN.md); all Studio results remain **Not run**.
  5. Verify mobile/tablet safe areas and touch, then record MicroProfiler/instance/memory results.
  6. Resolve static analyzer setup (Roblox definitions/source mapping); StyLua passes and Selene has 0 errors with 126 warnings. See [TOOLING_LOOKUP.md](TOOLING_LOOKUP.md).
  7. Select and clear an original public title and listing art; see [ASSETS_NEEDED.md](ASSETS_NEEDED.md).
- The server currently refuses saves at the 4,194,304-byte per-key limit and warns at 87.5%; compaction/chunking is not implemented. Review the [Roblox DataStore limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits).
- Source version is `0.2.0`; publish only to a private test experience until the ordered Studio checks above pass. No public release has been made from this workspace.

## Creator Dashboard checklist

- [ ] Choose a cleared original experience title; `City Simulator` is a working folder/project label only.
- [ ] Add original description, icon, thumbnails, and tags. Draft copy/art direction is in [PHASE17.md](PHASE17.md); create/licence the assets before upload.
- [ ] Set max players only after host/guest and performance tests; current world model allows one active host city per server.
- [ ] Select supported devices only after desktop and mobile emulator tests pass; landscape is configured but touch usability is not verified.
- [ ] Complete the content maturity questionnaire based on actual gameplay and user-generated content features.
- [ ] Review privacy/data collection disclosures. The game uses Roblox DataStores for city saves; no monetization, ProcessReceipt, or external links exist, and `src/server/Services/ReleaseAnalytics.luau` is disabled by default (`ReleaseConfig.ENABLE_ANALYTICS = false`) and logs no personal data or save events.
- [ ] Enable API Services only in a separate published test experience for DataStore tests; verify live DataStore behavior in the intended production experience after rollout planning.
- [ ] Set private-server access and pricing only after visiting/co-op behavior is implemented and tested.
- [ ] Review accessibility, text readability, color contrast, and community-standard compliance on supported screen sizes.

## Release limitations

- Each server has one active shared city session; the host selects one of three personal city slots from the title menu. Guests join the host's active city.
- DataStore persistence requires a published experience. Studio without API access uses an in-memory fallback that does not persist after the server stops.
- When Studio DataStore access fails, the title menu falls back to temporary in-memory slot summaries and displays a notice. Use a separate published test experience with API Services enabled to test persistent saves.
- The source build can be verified with Rojo, but final multiplayer, device, and DataStore behavior must be tested in Roblox Studio.
- If the host's final save fails while leaving, the server preserves the last successful save, freezes the current session, and leaves the slot lease to expire normally so another server cannot immediately load stale data. Changes since that last save may be lost; verify the host-leave test in Studio.

## Verification and next blockers

- Use [TEST_PLAN.md](TEST_PLAN.md) for step-by-step Studio checks and its Not run results ledger.
- The slot storage, menu, and legacy-copy implementation is in [SLOT_MIGRATION_PLAN.md](SLOT_MIGRATION_PLAN.md). It has not yet been tested in a published Roblox test experience.
- Large-city measurement and compaction gates are in [SAVE_SIZE_PLAN.md](SAVE_SIZE_PLAN.md). No synthetic-size measurements exist yet; compaction is not implemented.
- Tool versions and approved-source digests are recorded in [TOOLING_LOOKUP.md](TOOLING_LOOKUP.md). The approved tool binaries are installed locally under the ignored `tools/bin/` folder; they are not bundled into the Roblox place.



### Tower pilot (v5 saves) rollback runbook

- `ReleaseConfig.ENABLE_LARGE_BUILDINGS` defaults to `false`. Ordinary cities without a large building continue saving lazily at schema **v4**; only a save containing an `office_tower_2x2` writes schema **v5**.
- **Back up before enabling the flag:** Before turning `ENABLE_LARGE_BUILDINGS = true` in the test experience, export or back up any pre-v5 test slot you want to preserve.
- **Rollback after any v5 save requires the pre-v5 slot backup:** Older v4 server builds fail closed on schema v5 (`Save schema 5 is newer than supported 4`) instead of stripping `largeBuilding` and flattening the 2×2 tower into a 1×1 cell. If you roll back to a v4 build after saving a v5 city, restore the pre-v5 slot backup via conditional `UpdateAsync`.
- **Flag-OFF preservation on v5 builds:** Setting `ENABLE_LARGE_BUILDINGS = false` on a v5-aware build refuses loading any city containing a tower with a plain-language message, releases the lease, and never clears or autosaves over the slot, preserving all tower data intact.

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
