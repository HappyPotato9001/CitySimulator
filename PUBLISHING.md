# Roblox publishing checklist

## Build the place file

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

## Content maturity questionnaire notes

Answer the Creator Dashboard questionnaire from the actual published build. Review violence/disasters and emergency scenarios, user-generated text (city/district names are filtered through Roblox TextService), social/co-op interactions, simulated gambling/purchases if ever added, and any user data or external links. Re-answer after a content or monetization change; do not infer answers from the game's city-builder genre alone.

## Current release blockers

- **Do not publish publicly yet.** Blockers are ordered by dependency:
  1. Finish wiring the three-slot index/lease foundation into session selection, then implement the approved menu behavior: New City only on empty slots; occupied slots offer Load/Delete with typed-name soft deletion and 30-day backup retention. See [SLOT_MIGRATION_PLAN.md](SLOT_MIGRATION_PLAN.md).
  2. The retry-safe legacy-copy protocol and v1/v2/v3/v4/corrupt/double-run/failure pure tests are implemented, but the DataStore path is not wired into startup and has not run in Studio. Next: integrate it into the title-screen flow and verify on disposable test accounts.
  3. The Studio-only synthetic size estimator/generator is implemented; run it and record actual small/medium/large bytes. If the large profile exceeds roughly half the cap, propose compaction savings and migration impact before coding it; see [SAVE_SIZE_PLAN.md](SAVE_SIZE_PLAN.md).
  4. Complete the separate-experience DataStore, host/guest, host-leave, shutdown, remote fuzz, and old-save tests. The result ledger is [TEST_PLAN.md](TEST_PLAN.md); every item is currently **Not run**.
  5. Verify mobile/tablet/real-phone safe areas and touch, then collect MicroProfiler/instance/memory results before choosing player caps or supported devices.
  6. StyLua check/format passes and Selene reports no errors (146 warnings remain). Luau analyzer output is inconclusive without Roblox API definitions and Rojo mapping. See [TOOLING_LOOKUP.md](TOOLING_LOOKUP.md).
  7. Select and clear an original public title and listing art; see [ASSETS_NEEDED.md](ASSETS_NEEDED.md).
- The server currently refuses saves at the 4,194,304-byte per-key limit and warns at 87.5%; compaction/chunking is not implemented. Review the [Roblox DataStore limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits).

## Creator Dashboard checklist

- [ ] Choose a cleared original experience title; `City Simulator` is a working folder/project label only.
- [ ] Add original description, icon, thumbnails, and tags. Draft copy/art direction is in [PHASE17.md](PHASE17.md); create/licence the assets before upload.
- [ ] Set max players only after host/guest and performance tests; current world model allows one active host city per server.
- [ ] Select supported devices only after desktop and mobile emulator tests pass; landscape is configured but touch usability is not verified.
- [ ] Complete the content maturity questionnaire based on actual gameplay and user-generated content features.
- [ ] Review privacy/data collection disclosures. The game uses Roblox DataStores for city saves; source references no AnalyticsService events, no monetization, no ProcessReceipt, and no external links.
- [ ] Enable API Services only in a separate published test experience for DataStore tests; verify live DataStore behavior in the intended production experience after rollout planning.
- [ ] Set private-server access and pricing only after visiting/co-op behavior is implemented and tested.
- [ ] Review accessibility, text readability, color contrast, and community-standard compliance on supported screen sizes.

## Release limitations

- The game currently uses one shared city per server. The first player owns that server's saved city; independent city slots and a title/menu flow are not implemented.
- DataStore persistence requires a published experience. Studio without API access uses an in-memory fallback that does not persist after the server stops.
- The source build can be verified with Rojo, but final multiplayer, device, and DataStore behavior must be tested in Roblox Studio.
- If the host's final save fails while leaving, the server preserves the last successful save and freezes the current session. Changes since that last save may be lost; check Save Status and server Output during the host-leave test.

## Verification and next blockers

- Use [TEST_PLAN.md](TEST_PLAN.md) for step-by-step Studio checks and its Not run results ledger.
- The proposed slot storage and legacy-copy protocol is in [SLOT_MIGRATION_PLAN.md](SLOT_MIGRATION_PLAN.md). Slot selection and legacy migration are not implemented; occupied-slot replacement needs an owner decision before any implementation that could overwrite a city.
- Large-city measurement and compaction gates are in [SAVE_SIZE_PLAN.md](SAVE_SIZE_PLAN.md). No synthetic-size measurements exist yet; compaction is not implemented.
- Tool versions and approved-source digests are recorded in [TOOLING_LOOKUP.md](TOOLING_LOOKUP.md). No tools have been installed.


