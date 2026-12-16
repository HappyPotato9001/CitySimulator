# Roblox Studio test plan

Run the persistence and migration cases only in a separate published test experience and disposable test accounts. Do not enable Studio API Services against the production experience or reuse live player keys.

## Ordered RC Studio test sequence

Do not recommend or open public launch until every step below is executed by hand in Roblox Studio / private test experience and marked **Passed**.

| Order | Step | Linked checks | Status |
|---:|---|---|---|
| 1 | **Slot and migration tests** (3-slot create/load/isolation, soft delete + 30-day backup/restore, lock contention, failed-load-no-write, legacy v1–v4 + corrupt copy to slot 1, double-run & crash recovery, retained staging metadata) | `SLOT-1`..`SLOT-10`, `MIG-1`..`MIG-7`, `DS-1`, `DS-3`, `TEXT-1`, `REM-1` | Local suites passed. Private round trip still pending. |
| 2 | **Tower save/load with flag on and off** (`ENABLE_LARGE_BUILDINGS = true`: 2×2 Commercial placement/rotation/frontage/refund + v5 save/load round trip + lazy v4 for ordinary cities; `ENABLE_LARGE_BUILDINGS = false`: v5 tower city refuses load cleanly with zero overwrite) | `TWR-1`, `TWR-2`, `TWR-3` | Not run |
| 3 | **Entering buildings (desktop, mobile emulator, two clients)** (single-cell R/C entry, prompt + `F` + touch `Enter building` + persistent `Exit`, demolition evacuation, Normal 3/8 and Low 1/4 caps, spawn reuse, save-while-inside; optional `ENABLE_TOWER_INTERIORS = true` lift check) | `Single-cell interiors (Phase 18)` | Not run |
| 4 | **Host leave** (two clients, one inside a building: host leaves with both successful and failed final saves; verify evacuation, `CitySessionEnded` modal + accurate save-result text, guest read-only lock, failed-save lease retention, and Return to Menu teleport in private published experience) | `MP-1`, `MP-2`, `MP-3`, `SLOT-9` | Not run |
| 5 | **DataStore outage** (Studio without API access temporary-slot fallback notice; simulated cloud read/write outage confirming failed load/write never overwrites last good city or leaves partial migration markers) | `DS-2`, `DS-3`, `SLOT-5` | Not run |
| 6 | **HUD flag on and off** (`ENABLE_HUD_LAYOUT = false` baseline HUD + `ENABLE_HUD_LAYOUT = true` Inspect Overview/Details tabs and desktop vertical views rail; confirm zero duplicate `CityHUD`, safe-area compliance, and clean toggle) | `HUD-1` | Not run |
| 7 | **Real phone** (landscape notches/safe areas, `>= 44×44` touch targets, touch hold tooltips, two-finger camera pan during placement, new mobile city starts at `visualQuality = 1` Low while existing saved quality is untouched, 10-min medium-city soak) | `MOB-1`, `MOB-2`, `MOB-3` | Not run |
| 8 | **MicroProfiler captures at three city sizes** (Small, Medium, Large via `StudioPerfHarness` + `StudioSaveSizeHarness` `SIZE-1`, recording server tick median/p95, client frame median/p95, client memory, BaseParts, vehicle/ped counts, and Studio `HttpService:JSONEncode` bytes) | `SIZE-1`, `PERF-1`, `PERF-2`, `PERF-3` | Not run |
| 9 | **Watching one new player** (uncoached first-10-minutes session from empty Slot 1 using `FIRST_CITY_OBSERVER.md`, timing first road → zone → home → utilities → 100 pop, recording stuck points and recovery paths) | `First ten minutes` | Not run |

## Results ledger

All checks begin **Not run**. Record build/commit, date, place ID, device, tester, and evidence link in Notes when executing each procedure.

| ID | Check | Result | Date / place / evidence |
|---|---|---|---|
| MP-1 | Two-client host/guest permissions | Not run | |
| MP-2 | Host departure, session end, and guest state | Not run | |
| MP-3 | Server shutdown save | Not run | |
| DS-1 | Test-experience save/rejoin round trip | Not run | |
| DS-2 | DataStore outage/failure safety | Not run | |
| DS-3 | Studio without API access shows temporary city slots instead of unavailable list | Not run | |
| SLOT-1 | Three-slot create/load/isolation | Not run | |
| SLOT-2 | Occupied slot offers Load/Delete; New City rejects occupied slot | Not run | |
| SLOT-3 | Typed-name soft delete, backup retained 30+ days, restore runbook | Not run | |
| SLOT-4 | Per-player/per-slot concurrent lock contention; no early lock steal | Not run | |
| SLOT-5 | Failed load offers Retry/Back and performs no write | Not run | |
| SLOT-6 | Delete race makes a new verified backup of changed data | Not run | |
| SLOT-7 | Delete interruption after backup and after tombstone | Not run | |
| SLOT-8 | Restore refuses a live slot and accepts only matching tombstone | Not run | |
| SLOT-9 | Host leave after failed save retains lease until expiry | Not run | |
| SLOT-10 | New City over verified delete tombstone replaces atomically; cancels on concurrent restore | Not run | |
| MIG-1 | Legacy save copied to slot 1, idempotently | Not run | |
| MIG-2 | v1/v2/v3/v4/corrupt legacy copies preserve legacy key | Not run | |
| MIG-3 | Migration double-run and injected mid-failure retry | Not run | |
| MIG-4 | Copying state blocks slot 1; corrupt stage and mismatched markerless copy fail closed | Not run | |
| MIG-5 | Migration crash recovery at each write/read/marker/index boundary | Not run | |
| MIG-6 | Migration marker survives autosave; completed staging stays retained and untouched on rejoin | Not run | |
| MIG-7 | Legacy modified mid-migration while copying: staging copy wins; menu shows "Finishing your city upgrade" | Not run | |
| TWR-1 | Tower pilot (`ENABLE_LARGE_BUILDINGS = true`): 2×2 Commercial placement, rotation, frontage, footprint reservation, demolish refund, undo/redo disabled | Not run | |
| TWR-2 | Tower pilot v5 save/load round trip & lazy v4 for ordinary cities | Not run | |
| TWR-3 | Tower pilot flag OFF (`ENABLE_LARGE_BUILDINGS = false`) refuses load of v5 tower city without overwriting data | Not run | |
| HUD-1 | HUD layout flag (`ENABLE_HUD_LAYOUT`) OFF baseline vs ON Overview/Details tabs and desktop views rail | Not run | |
| SIZE-1 | Studio-gated synthetic small/medium/large size breakdown (`HttpService:JSONEncode`) | Not run | |
| MOB-1 | Studio device emulator layout and touch | Not run | |
| MOB-2 | Real phone/tablet touch and safe areas | Not run | |
| MOB-3 | New mobile city defaults to Visual Quality Low (1); existing saved quality preserved unchanged | Not run | |
| PERF-1 | Small-city MicroProfiler capture | Not run | |
| PERF-2 | Medium-city MicroProfiler capture | Not run | |
| PERF-3 | Large-city MicroProfiler capture and save-size measurement | Not run | |
| TEXT-1 | New and legacy city/district/transit names | Not run | |
| REM-1 | Invalid remote payload, pre-ready blocking, `RequestManualSave` 10s cooldown, and guest-permission checks | Not run | |
| ECO-1 | Emergency bond: refused at >= \$150 / with income / for guests; broke city gets +\$5,000 once; budget shows bond owed; 15% of income repays \$5,500 total; save/rejoin keeps debt; second bond refused | Not run | |

## MP-1 — Two-client permissions

1. Publish a private test experience from the current Rojo build. In Creator Dashboard, enable access only for the test account(s); keep the experience private.
2. In Studio, open **Test → Start** with one server and two clients. Record which user becomes host.
3. As the guest, attempt road placement, zoning, district creation, economy changes, manual save, and guest-permission changes while host permission is off.
4. Confirm guest construction is denied and host-only actions return plain-language errors; confirm no money, city, or save state changes.
5. As host, enable guest building. Have the guest place a road/zone, then confirm permitted construction succeeds while taxes, economy, save, and permission controls remain host-only.
6. Stop the test and inspect both server and client Output for unhandled errors.

**Expected:** Guest actions follow the documented server allowlist; the host save remains the only save; rejected actions do not mutate state.

## SLOT-1/2 — Slot selection, create/load, and isolation

1. Publish a private test build with API Services enabled only for the test experience. Use a disposable test account.
2. Join with one client. Confirm the title menu shows three empty slots, Settings, Credits, and a retry state while the server checks the slot index.
3. Create a city in slot 2, build a recognizable road/zone, save, and leave. Rejoin and confirm only slot 2 is occupied; check its name, population, saved time, app version, and schema version.
4. Load slot 2 and verify the city. Create a separate city in slot 3 and confirm its save does not change slot 2.
5. Confirm occupied slots show Load/Delete and no New City. Submit a direct New request for an occupied slot and confirm it is rejected without changing the city blob.

**Expected:** The title screen reads lightweight summaries only. New City succeeds only on an empty slot; Load restores only the chosen slot.

## SLOT-3 — Typed soft delete and recovery copy

1. Record the test slot value/hash and the filtered city name.
2. Try an incorrect typed name and confirm no city or index change.
3. Confirm deletion with the exact displayed name. Verify a timestamped `deleted` backup exists, its value matches the original, and the source slot is empty only after verification.
4. Confirm no automatic cleanup removes backup keys. Follow the documented recovery steps on a test copy and verify the restored city.

**Expected:** A backup is verified before the source slot is removed. Backup failure or mismatch leaves the source city intact.

## SLOT-4 — Per-slot lock contention

1. Join the same test owner and slot from two servers while the first stays open.
2. Attempt load and delete from the second server. Confirm a plain-language lock message and no city write.
3. Confirm the first lease remains valid and cannot be released by the second session. After first-session close/expiry, retry acquisition.

**Expected:** A live lock is never stolen early; lock errors fail closed, including in Studio.

## SLOT-5 — Load failure safety

1. In a disposable build, inject a DataStore read failure, corrupt payload, and restore/apply failure separately.
2. Confirm Retry and Back are offered and the slot key/hash remains unchanged after each failure.

**Expected:** No failed load becomes a blank city or writes to the selected slot.

## MP-2 — Host departure and session end

1. Start the same two-client session in the test experience. Build a small identifiable change and wait for a successful save.
2. Make a second change and have the host leave while the guest remains.
3. Observe the host final-save status and server Output. From the guest, attempt a mutation and request city state.
4. Rejoin in a new server as the test owner and inspect the saved city.

**Expected:** Host departure attempts to save then ends that shared session; remaining guests do not become owners or load their own save into the old world. A successful final save is present after rejoin; a failed final save preserves the previous good value and does not claim unsaved changes were saved.

## MP-3 — Shutdown save

1. In the disposable test place, create a city, make a change, and confirm dirty/save status.
2. Stop the server through Studio's test controls; repeat using a published private test server that is shut down through Creator Dashboard or by closing its last clients.
3. Rejoin and compare the final saved marker and city state. Capture server Output/logs where available.

**Expected:** `BindToClose` notifies connected players (`"Server updating — saving your city…"`), makes a bounded final save attempt within `BIND_TO_CLOSE_BUDGET`, notifies `"Server updating, your city is saved."` on success (or `"Server updating — your last saved city was preserved."` on failure/timeout), and releases the lease only if the final save succeeded. If Roblox ends the server before the write completes, status/logging does not report a false successful save and the prior successful save remains intact.

## DS-1 — DataStore round trip

1. Create a separate published test experience with the candidate place. Enable **Game Settings → Security → Enable Studio Access to API Services** only for this test experience.
2. Use a disposable account and record the active DataStore name/key prefix from `src/shared/SaveConfig.luau` and the slot design once implemented.
3. Join, create a city, note its name/money/road count, make a distinctive change, invoke **Settings → Save city now**, and wait for a successful save status.
4. Stop the server completely. Rejoin from a fresh server and compare the recorded values and distinctive change.
5. Repeat once with a known v4 legacy save before slot migration is enabled, and again after migration is enabled using the MIG-1 procedure.

**Expected:** The same city restores without data loss; status reports the save result accurately; legacy source key remains unchanged after migration.

## DS-2 — DataStore outage/failure safety

1. Start with a successful known-good save in the separate test experience; record its values and key/version.
2. For Studio-only fallback coverage, disable **Enable Studio Access to API Services**, restart the Studio server, and observe loading behavior. Do not use production keys.
3. Confirm failed cloud access does not write a blank fallback city over the known-good key. Re-enable API access and rejoin in a fresh server to verify the key is intact.
4. For write-failure coverage, use an explicit Studio-only fault-injection hook if one is added. Force the city write to fail after a prior successful save, then re-enable writes and reload. Do not edit or delete a live DataStore key to simulate an outage.
5. Repeat for slot-index and slot-blob writes after those stores exist. Verify no partial migration marker is left after either write fails.

**Expected:** A failed read blocks destructive replacement; a failed city/slot write preserves the prior good value and leaves migration unmarked. Error text tells the player to retry without claiming success.

## DS-3 — Studio preview without API access

1. In Studio only, disable API Services and start a fresh local server.
2. Confirm the title menu lists three empty slots and shows the temporary-storage notice instead of “City list unavailable.”
3. Create a city and confirm it runs and saves during that server session.
4. Stop and start a new server; confirm the temporary city is gone. Do not run this test against production data.

**Expected:** Studio remains playable using session-local slot summaries, leases, and city data. The UI clearly says these saves are temporary. Live servers continue to fail closed if cloud storage is unavailable.

## SLOT-1 — Slot behavior

1. With a disposable user in the test experience, open the title menu and create a city in slot 1. Repeat for slots 2 and 3 with distinct names and constructions.
2. Leave and rejoin. Load each slot, verify its summary and construction, then confirm switching slots never exposes another slot's world.
3. Attempt slot 0, slot 4, invalid slot payloads, and concurrent same-slot sessions from two servers.
4. Confirm the per-slot lock allows one active writer and denies/fails closed for the second session; confirm different slots can be independently loaded if the server model permits.

**Expected:** Exactly three independently keyed slots, accurate lightweight summaries, and owner+slot locks. Invalid or unreadable summaries never start an empty overwrite.

## Slot Studio tests — run in this order

Use a separate published test experience and disposable accounts. Keep each result **Not run** until you have Studio evidence.

1. **New city in an empty slot:** Create a city, save, rejoin, and load it.
2. **Slot isolation:** Put distinct cities in slots 1–3; confirm each loads its own data.
3. **Load:** Rejoin from another server and verify the selected city and summary.
4. **Soft delete and restore:** Type the exact city name, verify it is backed up, then restore only into a slot still holding its matching tombstone.
5. **Lock contention:** Hold one slot in server A, try it in server B, and confirm the lock is not stolen early; also try a different slot.
6. **Failed-load-no-write:** Inject a load failure, retry/back out, then verify the stored slot is unchanged.
7. **Legacy copy into slot 1:** Seed v1–v4 legacy fixtures and verify the source key stays unchanged.
8. **Double run and crash recovery:** Repeat migration, then inject crashes after stage write, copying-index write, markerless slot write, markerless read-back, marker write, and completion-index write. Retry each; copying state must block slot 1.
9. **Host leave:** Test successful final save and failed final save with two clients; guests must see the correct session-end outcome and the failed-save lease must not be stolen before expiry.

## MIG-1 — Legacy save copy to slot 1

1. In the separate test experience, use a disposable owner with a known pre-slot legacy save. Record the legacy DataStore key and a stable hash/summary of its raw value.
2. Join and trigger migration. Confirm the game copies the legacy value into slot 1 and verifies the new slot blob before writing the slot-index migration marker.
3. Stop/restart and trigger migration a second time. Compare slot 1 and legacy values to their prior hashes/summaries.
4. Simulate a slot-blob write failure and then a slot-index write failure using the Studio-only fault hook. Restart after each failure and retry.
5. After each retry, confirm the old legacy key still exists and is unchanged. Confirm failures never mark migration complete or replace a valid slot with defaults.

**Expected:** Idempotent copy into slot 1; legacy key stays as backup; index marker is committed only after slot data is verified; retries recover without duplication or loss.

## MIG-2/3 — Schema coverage, idempotence, and injected failures

1. Run `lune run tests/SlotMigrationCore.test.luau` and capture its output.
2. In a separate published test experience, seed disposable legacy fixtures for schemas v1, v2, v3, v4, and one corrupt payload using a reviewed test-only tool. Record original legacy values/hashes.
3. Join each account. Verify valid v1–v4 copies reach slot 1, corrupt data stays unchanged with a recovery message, and each legacy key remains exactly unchanged.
4. Seed both an occupied slot 1 and a legacy value; confirm neither is replaced and the menu reports a conflict.
5. Inject failure after stage write, after copying-index write, after markerless slot write, after markerless read-back, after marker write, and after completion-index write. Retry each and verify the markerless value only proceeds when its checksum matches the copying summary.
6. Corrupt or remove the staging value while the index says copying; confirm migration stops with a plain-language message and never rereads legacy or overwrites the slot. Verify orphan stage values are never auto-removed.

**Expected:** Migration is retry-safe, corrupt/ambiguous values are preserved, index completion follows data verification, and there is no write path to a legacy key.

## MOB-1 — Studio device emulator

1. In Studio, open **Test → Device Emulator** and select representative small phone, large phone, and tablet profiles in landscape.
2. Check every HUD edge against the device safe area; open each major panel and settings; check text truncation, scrolling, close controls, overlays, and buttons.
3. Use touch emulation to place roads/zones, select/bulldoze, operate toolbar and settings, pinch zoom, and two-finger pan.
4. Verify minimum touch targets are at least 44×44 logical pixels and that no required control is clipped or overlaps another.

**Expected:** Critical controls remain visible and usable at each supported viewport; city camera gestures do not trigger placement; text remains readable without clipping.

## MOB-2 — Real phone/tablet

1. Install the private test build on one lower-end supported phone and one tablet if tablets are supported.
2. Check landscape orientation, notches/system safe areas, tap target reachability, text size, panel scrolling, placement precision, pinch zoom, two-finger pan, and network error messages.
3. Run for ten minutes in a medium city and record FPS impression, thermal/battery behavior, memory if exposed, and any touch/UI regressions.

**Expected:** No clipped controls, accidental world actions from UI taps, unresponsive camera gestures, or session-ending errors. Record device model/OS and video or screenshots.

## HUD-1 — HUD layout flag on and off

1. With default `ReleaseConfig.ENABLE_HUD_LAYOUT = false`, open Play Solo on desktop and phone emulator. Confirm a single `CityHUD` ScreenGui exists, the standard Inspect panel and Views bar work without overlap, and all controls stay inside safe areas.
2. Temporarily set `ReleaseConfig.ENABLE_HUD_LAYOUT = true` in a disposable Studio test build and reload Play Solo on desktop and phone emulator.
3. Inspect a developed building and switch between **Overview** and **Details** tabs; verify both render cleanly without overlapping the Bulldoze/Close buttons.
4. On desktop (`>= 1024` px wide), verify the vertical right-side Views rail opens/closes overlays without colliding with notifications or the mode bar. Revert `ENABLE_HUD_LAYOUT = false` afterward.

**Expected:** Both flag states render cleanly with a single `CityHUD`, zero overlapping panels, and no unhandled client errors.

## MOB-3 — Mobile default visual quality

1. Using a touch-only phone emulator or real phone (no physical keyboard) and an empty disposable slot, create a **New City**. Open **Settings** and confirm Visual Quality reads **Low** (`1`), then save, stop, and rejoin to verify it stays **Low**.
2. Change Visual Quality to **Medium** (`2`) or **High** (`3`), save, stop, and rejoin on the same phone; confirm the saved setting is preserved verbatim and never overwritten back to Low.
3. Load a pre-existing desktop or v3/v4 save on the phone; confirm existing saves keep their stored setting (or runtime Medium `2` when unset) without being downgraded.

**Expected:** Only brand-new cities created on touch-only mobile start on Low (`1`); all existing cities and explicit user choices remain unchanged.

## PERF-1/2/3 — MicroProfiler and size captures

1. Use the separate test experience. Prepare repeatable small, medium, and large cities from the same generation/build recipe; never generate them in a production place.
2. Start a server and one client. Open MicroProfiler with **Ctrl+F6** (or Studio's MicroProfiler command), run the city for at least 60 seconds after warmup, and capture both server and client traces.
3. For each size, record total `Workspace` descendants/Parts, server simulation tick duration (median and p95 over the capture), client frame time (median and p95), client memory, and server memory if available.
4. Save the city in the test place, JSON-encode the same save payload shape in the test-only estimator, and record serialized bytes and percent of 4,194,304 bytes.
5. At large size, test a write just below and just above the rejection threshold with a prior known-good save. Reopen it after each attempt and verify the last good value survives a rejected write.
6. Attach traces, place/build recipe, hardware, client count, and result to the ledger row. Do not claim a target FPS without repeated captures on stated hardware.

| City size | Workspace descendants | BaseParts | Server tick median / p95 | Client frame median / p95 | Client memory | Serialized bytes / 4 MiB | Result |
|---|---:|---:|---:|---:|---:|---:|---|
| Small | Not run | Not run | Not run | Not run | Not run | Not run | Not run |
| Medium | Not run | Not run | Not run | Not run | Not run | Not run | Not run |
| Large | Not run | Not run | Not run | Not run | Not run | Not run | Not run |

**Expected:** Repeatable metrics exist for all three city sizes; the size estimator agrees with the encoded DataStore payload; over-limit writes leave the last known-good key untouched and show a clear warning.

**Harness (size & live performance):**
- Copy `tests/StudioSaveSizeHarness.server.luau` to ServerScriptService in Studio and run once to print total JSON bytes, cap percentage, entity counts, and per-section bytes for small, medium, and large synthetic payloads.
- For in-memory Studio Part/instance profiling without modifying any DataStore save, open the Server Command Bar in a Studio session and run:
  ```lua
  local StudioPerfHarness = require(game.ServerScriptService.Server.Services.StudioPerfHarness)
  StudioPerfHarness.spawnSyntheticCity("small")  -- or "medium", "large"
  ```
  Wait 60s for warmup, capture both Client (**Ctrl+F6**) and Server MicroProfiler dumps across Visual Quality **Low (1)**, **Medium (2)**, and **High (3)** in Settings, inspect `[StudioPerf]` counter logs (printed every 30s in Studio), and clear with `StudioPerfHarness.clearSyntheticCity()` when finished. Never run against production keys.

| Preset & Quality Tier | Server Heartbeat median / p95 | Client frame median / p95 | Client memory | Active vehicle visuals | Active pedestrians | Total City Parts | Result |
|---|---:|---:|---:|---:|---:|---:|---|
| Small / Low (1) | Not run | Not run | Not run | Not run | Not run | Not run | Not run |
| Medium / Medium (2) | Not run | Not run | Not run | Not run | Not run | Not run | Not run |
| Large / High (3) | Not run | Not run | Not run | Not run | Not run | Not run | Not run |
| Large / Low (1) | Not run | Not run | Not run | Not run | Not run | Not run | Not run |

## TEXT-1 — Filtered and persisted names

1. In the test experience, set city, district, and bus-route names with benign text; verify other clients see the same broadcast-filtered values.
2. Load a test copy containing legacy city/district/route names and verify loaded names are filtered before display.
3. Use Roblox's documented test mechanisms for a filtering-service failure if available; otherwise record the failure case as not run and verify from code that new names reject and stored names use safe defaults.

**Expected:** No raw client-authored or legacy saved name is broadcast before filtering.

## REM-1 — Invalid remotes

1. In a disposable Studio session, use a test harness to submit NaN/infinity, invalid enums, negative/out-of-range coordinates, deep/oversized tables, wrong types, and rapid repeated calls.
2. Repeat as a guest while guest building is disabled and for host-only economy/save actions.
3. Check server Output and compare the world, balances, save status, and lock state before/after rejected requests.

**Expected:** Invalid or unauthorized requests are rate-limited/rejected, make no state changes, and produce no unhandled server errors.



## Single-cell interiors (Phase 18)

Use the rebuilt place in a disposable city slot. All entries below remain **Not run**.

| Check | Manual Studio procedure | Status |
| --- | --- | --- |
| Desktop walk-up, supported types, views | Play Solo, load or create a city, find a low-level home, Level 3+ apartments, low-level shop, and single-cell Level 4+ office. Switch to Citizen with M. At each lit door, trigger the prompt once and use F on another entry. Walk and look in first and third person. Verify the name, Floor 1 and real stats, then exit using the street prompt and the persistent Exit button. Confirm the character returns in front of the same building. Check that a 2×2 tower has no new prompt. | Not run |
| Range, invalid requests, spam | In a disposable test session, exercise type, length, extra arguments, NaN/inf, behind-door, over-12-stud, no vehicle access, and repeated enter/exit cases using the test client. Inspect the three counters on the Interiors folder and confirm no duplicate sessions or leftover room Parts. | Not run |
| Recovery on desktop | Reset the character indoors and verify the next character returns at the exterior. Re-enter, switch to Manager, then re-enter and remove the room or floor from Explorer. Verify return and cleanup. Test blocked doorway approach and fail-safe return. | Not run |
| Phone and tablet | Use Studio Device Emulator with a landscape phone preset and touch simulation, then a tablet preset. In Citizen mode, approach a lit door. Tap Enter building, walk and look using touch, move away from the street door, and tap Exit. Verify both controls are reachable inside the safe area. Test Reduced Motion enabled. | Not run |
| Gamepad | Connect a gamepad. As a Citizen, approach the door, enter with X, walk/look, exit with X from away from the pad, and repeat with the native prompt. | Not run |
| Two clients and demolition | Start Server with two clients. Both enter the same home and see each other. One exits, switches to Manager, and demolishes the occupied building. Verify the other player is outside before the exterior disappears and the counters return to zero. Repeat with an exterior upgrade while both are inside to check room stability. | Not run |
| Spawn reuse and delayed return | Start with three clients in one room. Have the second player leave and re-enter while the first and third stay at their entry positions. Confirm the returning player uses the free position. Reset a player indoors and verify the return applies to the replacement character. | Not run |
| Low and normal caps | Start a multi-client server. Leave one player in each of three distinct rooms and attempt a fourth room. Fill a room with eight players and try a ninth. With host Visual Quality Low, repeat for one room and four occupants. Verify a refused player remains outside and cleanup frees a room or spot. Switch to Low with rooms occupied and verify return before lower-tier admission. | Not run |
| Save while inside | In a private test experience, have the host save via the existing/manual save path while a guest is inside. Rejoin after stopping the server. Confirm the building persists, a new interior is generated only on entry, and no character spawns inside on load. | Not run |
| Host leave, disconnect, shutdown | With a guest inside, disconnect the host. Confirm the guest is evacuated before the session-end screen. Use Return to Menu in a private published test experience because TeleportService cannot be verified through Studio play. Repeat with guest disconnect and server shutdown and inspect cleanup/server output. | Not run |
| Tower lobby & floor-2 lift (`ENABLE_TOWER_INTERIORS = true`) | With both `ENABLE_LARGE_BUILDINGS = true` and `ENABLE_TOWER_INTERIORS = true`, enter an `office_tower_2x2` lobby, ride the lift (`L` / prompt) to Floor 2, verify HUD shows `Floor 2` and `ActiveInteriors` increments by 1, descend or Exit directly to the street, verify `room.upper` destroys when empty, and verify Low tier refuses opening Floor 2 with a notice while keeping street exit working. | Not run |

## First ten minutes

For the release candidate, check the slot picker at desktop and phone widths before creating a city. Open City growth and inspect a fully developed building on both sizes. Verify details scroll while action buttons stay visible. In a two-client test, use Drive near an aircraft and Fly near a car, then repeat with the requested vehicle occupied. Only an eligible available vehicle should board, or the player should return to Citizen with a message. These checks are **Not run**.

| Check | Procedure | Status |
| --- | --- | --- |
| Fresh Slot 1 desktop | Play Solo with a disposable empty Slot 1 at speed 1. Time the first road, adjacent zone, milestone, home, power, water, 25 residents and 100 residents. Record whether the first home appears in 60–90 seconds from HUD ready. | Not run |
| Fresh phone emulator | Repeat in landscape touch emulation. Use Select to pan with one finger, then draw with construction tools. Confirm a road and utility line, cancel a zone, and verify cancel costs nothing. Place a power plant and water tower using Confirm build. | Not run |
| Skip and replay | Skip the guide, reopen it from Settings, and verify steps follow current world state. Try completing without supplying water and confirm the server rejects completion. | Not run |
| Broke and no income | Use a disposable city with zero revenue and a refundable road or eligible Undo action. Follow Next move and verify the actual refund without doubling the balance. Test the no-assets case and record it as unresolved if it occurs. | Not run |
| Rejections and markers | Attempt insufficient funds, blocked road, blocked facility footprint, blocked pipe, invalid zone, outside map, and empty demolition. Check text and actual blocking tile when available. | Not run |
| Hint and goals | Use Next move on desktop and phone. Verify plant vs line, tower vs pipe, busy roads, and affordable recovery. Open Goals and confirm first unearned milestone and stage. Verify an earned reward is only issued once. | Not run |
| Early disaster and visual feedback | At speed 1, verify disaster rolls are suspended through day 120. Verify first-home feedback, treasury readout, night windows, weather, pedestrians and traffic under Low and Normal quality. Repeat with Reduced Motion and confirm silence with empty sound slots. | Not run |
| Uncoached first session | Follow the observer sheet with a player unfamiliar with the game. | Not run |

## Retained staging integration

| Private test experience | Expected | Result |
|---|---|---|
| Complete migration, rejoin twice, open the menu and autosave | Only the slot loads. The stage version stays fixed. The index preserves its retention metadata. | Not run |
| Delete and conditionally restore slot 1 | Retained key and checksum survive both index writes. Migration never restarts. | Not run |
| Old summary with missing flag, then wrong-type flag | Missing loads. False or wrong type fails validation before a write. | Not run |
| Marked value from a pre-verification build | Preserve originals and follow the conflict runbook. | Not run |

## UI polish verification

| Case | Steps and expected outcome | Result |
|---|---|---|
| UI-P1 Desktop | Open each dock category. Hover, press, move off, release, and toggle selection. The final state follows the pointer and selected tool. Open Help and verify the current tool name, configured cost where present, and placement hint. | Not run |
| UI-P2 Emulator | Test landscape at small phone, large phone and tablet sizes. Open a tool tray, scroll horizontally, select a tool and tap Help. Check for clipping, 44 px action targets, visible Close, and a readable multiline toast. | Not run |
| UI-P3 Real phone | On both landscape orientations, test safe areas, hold and tap help, overlays and labels, reduced motion, and the construction confirm/cancel path. Changing funds should keep the balance readable without flashing. | Not run |
| UI-P4 First player | Use a disposable city on a real phone. Start the timer when the HUD is ready and follow FIRST_CITY_OBSERVER.md. Record first road, first adjacent residential zone, home, supplied power and water, and 100 residents or “unreached.” | Not run |

## Building remake pilot — Not run

1. Build two disposable local copies from the same commit. Keep ENABLE_BUILDING_REMAKE false in one and set it true in the other. Use the same visual quality, district theme, and city layout. Check the coverage matrix in PROGRESS_F.md, record model Parts and RemakeDetailParts, and compare entrance alignment from all four road sides.
2. Desktop Play Solo. In Citizen mode, enter and exit a home, apartment, shop, office and factory office using the prompt, F, the mat and HUD Exit. Try from behind the door, try again while already inside, and repeat after demolishing the building. Force a respawn and switch to Manager while inside. Verify the character returns outside.
3. Device Emulator. Repeat the available entries on a small landscape phone. Check the touch target, view and movement controls, Reduced Motion, and visible Exit.
4. Local Server with two clients. Enter one room together. Demolish the occupied building, repeat with host departure, repeat with a guest leaving, and test mixed-room capacity. Verify evacuation, room cleanup, and a normal return to the menu.
5. Switch host quality to Low. Verify the one-room, four-occupant limits, rejection message, and counts on the Interiors folder. Toggle all relevant flags independently. Use copies of an older disposable save to verify identical city values when comparing builds.

Civic, attraction and completed mega-project interiors remain blocked pending lifecycle integration. No pass is recorded for those categories.

## Desktop Play Solo observation — December 1, 2026

The local place showed the three-slot picker and created a temporary Studio city. The guide selected Local Road, a single road segment was accepted, and the guide advanced to residential zoning. One lot adjacent to the road was accepted and produced the first-home and First Steps notifications. The guide advanced to Connect electricity. The run resumed an existing session, so it supplies no first-home timing measurement. At the narrow Studio viewport the camera left much of the buildable map offscreen and several toolbar labels were truncated. Utilities, interior entry, mobile emulation, two-client behavior and live saves remain Not run for this observation.

## Public building entry pilot — Not run

In a disposable Studio build, enable ENABLE_PUBLIC_INTERIORS in ReleaseConfig. Optionally turn on ENABLE_BUILDING_REMAKE to compare the new exterior detailing. Place buildings beside roads on different sides of their lots. In Citizen mode, test entry on foot using the prompt, F and touch, then exit via the mat and HUD. Cover FireStation, PoliceStation, Clinic, Hospital, all three schools, all three waste services, Museum, Landmark, Stadium, ConventionCenter and all three hotels. Outdoor parks should have no room. Repeat for a completed mega-project that spawns a civic building or indoor attraction.

In a two-client session, demolish a civic building and an attraction while occupied. Check that each occupant returns outside and the room is removed. Repeat with respawn and mode changes, check Low capacity, and verify that a retired entrance ID cannot open a room.

## First neighborhood visit

| Check | Expected | Result |
|---|---|---|
| Baseline Desktop Play Solo, prior run | Temporary city, one road, adjacent residential zone, first home, electricity step | Passed in prior build |
| Updated desktop | After a home grows, choose Visit your first building, follow the door marker in Citizen, enter and exit, then return to Manager and continue utilities | Not run |
| Small landscape phone | Confirm action fits alongside the guide, use touch entry and Street exit, rotate and repeat | Not run |
| Two clients | Share a room, verify respawn and mode change, and demolish while occupied | Not run |
| Flagged architecture | Compare the porch, awning, and civic canopy and verify counts on each quality tier | Not run |
# HUD overhaul verification

| Check | Result | Observation |
| --- | --- | --- |
| Desktop Play Solo | Passed | Created a temporary city, opened More tools and the Power tray, opened Settings through City menu, and toggled Reduced motion. Studio showed Settings saved. |
| iPhone XR landscape before input fix | Failed | Create city and the inspector's Close button also selected a lot behind the UI. |
| iPhone XR landscape after input fix | Not run | Studio did not expose a window on relaunch. Retest Create city, opening and closing the inspector, and tapping a lot directly. |
| Physical touch device and two-client UI | Not run | |

## Single-cell entrance fallback

In a disposable Studio place, check the baseline with ENABLE_PILOT_ENTRANCES off, then enable it. Inspect a level 1–2 house, a commercial shop and a level 4–5 commercial office from the street. Check nearest-road alignment, appearance, entry, exit and restoration of the existing room. Repeat in landscape phone emulation with touch, two clients, Low quality and finally a frame-time capture. Test occupied demolition, character death, respawn, mode switch, host leave and shutdown. All Studio results: Not run. In-place traversal is blocked by floor area.

## Citizen scale sweep — Not run
Run the server-side StudioScaleProbe on a stock R15 dummy and optionally an already-local accessorized R15 dummy. Capture all six rows and the final restoration verdict. Observe the 0.12 preview for detached accessories, missing limbs and distorted proportions. Walkability, collision and camera remain separate tests.

## Vehicle upgrade pilot

| Order | Studio check | Result |
| --- | --- | --- |
| 1 | With flags off, compare fleet, garage, trips, caps and existing vehicle UI against a disposable 9ac3a7f baseline. | Not run |
| 2 | Enable ENABLE_VEHICLE_VISUALS. Observe repeated vehicle pool reuse and check that cabs match current body paint. Board and exit existing car, helicopter and airplane. Repeat takeoff and landing; record whether every exit reaches safe ground. | Not run |
| 3 | In landscape phone emulation, verify prompt reach, garage navigation and how to leave each vehicle. Repeat on a physical phone. Check gamepad entry, driving and exit separately. | Not run |
| 4 | With two clients, check simultaneous boarding, driver disconnect, respawn, mode switch and host leave. Try nearby pedestrian and AI contact in the disposable city. Watch for occupied vehicles that never release. | Not run |
| 5 | Compare Low, Medium and High at the same city size. Record active AI and Part counts, then capture desktop and mid-range mobile frame time with 80 AI vehicles. Run a long session and check pooled model counts after trips finish and roads are removed. | Not run |
| 6 | Once mechanics are available, exercise roads, sidewalks, grass, elevated roads, rain, flipping, recovery, braking, intersections, emergency yielding, bus dwell and trade trip parity. | Not run |


## Trains expansion Studio checks — Not run

| Check | Procedure | Result |
|---|---|---|
| Flag OFF parity | Keep `ENABLE_TRAINS = false` and `ENABLE_EXPRESS_PREVIEW = false`. Verify zero rail tools in Transit dock and old v4/v5 cities load unchanged. | Not run |
| Place tracks, crossings, and stations | Enable `ENABLE_TRAINS = true`. Place **Rail Track**, **Rail Curve L/R**, **Level Crossing** over a road, **Train Halt**, **Through Station**, and **Train Terminal**; rotate with `[`/`]`; demolish with **Demolish**. | Not run |
| Track-following shuttle | Place two stations connected by tracks/curves and verify the 2-car train spawns only when connected, follows exact straight + curve arc centerlines with no grass shortcuts, stops cleanly along platforms, and keeps both cars articulated via bogie chords. | Not run |
| Citizen boarding & cab driving | Switch to **Citizen (`M`)**, board with the **Drive Train** button or **`F`**/`ButtonX` while doors are open, verify default first-person **Cab POV** looking out the front windscreen with hidden avatar, toggle **View (`V`)** to Chase Cam, verify smooth non-inchworm movement (`coupledCarDistances` + monotonic braking), drive with **`W`/`S`/`Space`/`E`/`H`/`F`**, switch to Manager (`M`) mid-ride, and demolish station mid-ride to verify camera restore and safe ground evacuation. | Not run |
| Translucent 3D rail previews & snapping | Hover **Rail Track**, **Rail Curve L/R**, **Level Crossing**, **Train Halt**, **Through Station**, and **Train Terminal**; confirm translucent 3D `RailModelKit` ghost geometry with directional chevron (`blue` valid / `orange` invalid) renders without per-frame flicker and snaps heading cleanly to adjacent track exits unless rotated manually with `[`/`]`. | Not run |
| Translucent 3D station ghost previews | Hover **SmallHalt**, **ThroughStation**, and **Terminal** across `0°`, `90°`, `180°`, and `270°` rotations on clear and blocked (road/rail) tiles; confirm `0.5`/`0.35` translucent structures + `EntryMarker`/`ExitMarker` track alignment strips render cleanly without `ProximityPrompt`/`SurfaceGui` clutter and tint blue (valid) or orange (blocked). | Not run |
| Manual train spawn & flush station seams | Use **Spawn Train** in the Transit dock on a connected track stretch; click several points within one cell, near both buffers, and on a curve with two stations elsewhere. Verify the cab appears at the click within consist clearance, short track is rejected, tinted windows remain visible at night, and board/drive works (`F` + `W/S`), and confirm `SmallHalt`/`ThroughStation`/`Terminal` rails (`±2`, `Y = 0.45`) join flush with normal track segments and match preview arrow position/rotation at `0°/90°/180°/270°`. | Not run |
| Elevated rail viaducts & overpasses | While placing track, press `Q`/`E` (or `PageDown`/`PageUp`) to switch between Ground (`0`), Low Viaduct (`1`), and High Viaduct (`2`); verify concrete piers + parapets spawn within part budgets, elevated tracks cross cleanly over ground roads without Level Crossing conversion, and `0 -> 2` steep jumps are rejected. | Not run |
| Drag-to-lay straight tracks & auto crossings | Click and drag **Rail Track** across grass and perpendicular across an existing road; confirm the translucent 3D chain previews auto-promoted `LevelCrossing` over the road, rejects parallel road overlap in orange, and places the full chain on release in a single action. | Not run |
| Upgraded track geometry & HUDs (Desktop 1280×720) | Place **Rail Track**, **Curve L/R**, **Level Crossing**, elevated viaduct ramps (`E`/`Q`), and **Train Halt**; verify flush `±2` stud gauge and zero-gap seams, then open **Rail Lines** from Transit dock to create a line and spawn a train. Switch to **Citizen (`M`)**, verify **Drive Train** / **Board Train** prompt, **Driver Cab HUD** (`km/h` speedometer, `EB/B3–B1/N/P1–P4` notches, colorblind-safe Signal badge, action row), and compact **Passenger HUD** with zero overlap against `TopBar`, `Notify`, `ConstructionDock`, or `ModeBar`. | Not run |
| Touch placement & mobile HUD (Landscape Phone) | In Studio landscape phone emulation (`TouchEnabled`), drag/tap any rail piece, use **RailPlacementBar** (`Rotate`, `Height -/+`, `Lines`, `Build`, `Cancel` `>= 44×44` px) and **Driver Cab HUD** scrollable action bar; verify all buttons remain reachable without overlapping `CoreUISafeInsets` topbar or `ModeBar`. | Not run |
| Realistic train physics, safety & Cab POV | Board a train in **Citizen (`M`)** mode; verify notches `P1`–`P4` smooth acceleration, `N` coasting momentum, `B1`–`B3` deceleration, `Space`/`E-STOP` (`1.6×` EB latch + release at `N`), zero-speed `R` reverser lock + headlamp/taillamp swap, platform-side 0.6s sliding doors & stop accuracy feedback, ATP `RED` auto-stop & `YELLOW` speed limit, deadman vigilance brake, rotating wheelsets + `5°` curve banking + night `CityWindowGlow`, and **Cab POV** mullions/dashboard + sweeping wiper in `Rain`/`Storm` with `V` (`Cab`/`Chase`/`Window`) and safe exit. | Not run |
| Japanese EMU styling & One-Handle Mascon | Board as driver in **Citizen (`M`)**; verify left-hand Japanese Cab POV with panoramic frame, angled desk, animated **Mascon handle**, live `SurfaceGui` cab monitor, rain wiper, One-Handle Mascon notches (`P1–P4`, `N`, `B1–B7`, `EB`), `Std`/`Inv` toggle, `N` coast & `L` light keys, precision **Stop Position Gauge** lining up with the platform **2C STOP** sign (`Perfect Stop` within `±2m`), and clean flag-OFF / v6 save parity. | Not run |
| Passenger car seats & opening doors | With train docked and doors open (`T`/`Open Doors`), verify `TrailerCar` platform-side doors slide cleanly open (~`0.6s`) into pockets, walk inside through doorway, sit on any of the 4 longitudinal seats (`Board Train` or walk-in touch), close doors (`T`) to verify `CanCollide` engages and traction unlocks, ride smoothly via `SeatWeld`, stand/exit cleanly (`F`/`Exit`), and confirm Far/Low/Medium/High part counts stay within `CEILINGS.trailer`. | Not run |
| Rigid 2-car spacing, clear Cab POV & HUD fit | Spawn a 2-car train on a valid track (and verify short tracks refuse spawn cleanly without stacking), confirm `PowerCar` and `TrailerCar` stay rigidly spaced with zero stacking/inch-worming at both endpoints; board as driver in `Cab` POV forward & `REV` to confirm clear unobstructed view down the rails and restored visibility on `V` (`Chase`/`Window`)/exit; verify `N (Coast)` and all Cab HUD buttons fit unclipped with `"WASD walk · F interact · M Manager"` hidden while riding. | Not run |
| Japanese railway operations & timetable | Run automated shuttle between stations and observe clock-face departures, `On Time`/`+Xs Late` & dwell status on station/train `DestBoard` `SurfaceGui`s and HUD, feathered braking to a gentle stop, `0.5s` settle -> platform-only doors open -> `Doors Closing` warning -> interlock confirm -> `2s` terminal cab-changeover with warm/red lamp swap, and `CLEAR`/`REDUCED`/`CAUTION`/`STOP` signal holding. | Not run |
| Final QA failsafes & 2-client hardening | Exercise all 7 trap checks while driving/riding (`F` exit, `M` mode switch, station/track demolish mid-ride, character death/respawn, 2-client disconnect, host leave, `clearAll`/slot switch); verify 2-client cab lock, 5th passenger refusal (`MAX_PASSENGERS_PER_CAR = 4`), `Low` quality `MAX_TRAINS_LOW = 1` cap, guest build denial, `reducedMotion` instant snaps, and `ENABLE_TRAINS = false` parity. | Not run |
| Client motion with replication delay | At 60 FPS with simulated latency, watch all cars and gangways through curves and both terminal reversals. Verify steady spacing, cab sightlines, a clean berth stop, and instant platform-side door visuals with reduced motion. | Not run |
| Passenger fleet | In Rail Lines, select and spawn E235, N700S and Marunouchi 2000 on the same track in turn. Check the cab silhouette, livery on every car, boarding prompt, HUD name and terminal reversal. Verify Freight remains selectable. | Not run |
| 60 FPS motion, Commuter/Express, Route Strip & junctions | Toggle `Commuter` / `Express` in Rail Lines drawer and spawn both types; confirm aerodynamic Express nose & 128 km/h straight speed (`32` studs/s) vs 96 km/h Commuter (`24` studs/s), silky 60 FPS client motion with zero stutter/overlap, live horizontal Route Strip (`StartDot -> EndDot`, moving train marker, `DOORS: L/R`), and `Switch (Q)` junction toggle within 40 studs of a switch. | Not run |
| Multi-client & Low tier | Test 2 clients boarding/contending for the cab, driver disconnect evacuation, and Low visual quality caps. | Not run |
| Freight rail, multi-car consists, bridges & Train Depot | Place a **Train Depot** (`7×14`, `RailDepot`) and elevated bridge over a ground road; spawn **2/3/4-car Commuter/Express** (reversible rear `PowerCar` + passenger seats on 3–4 car consists) and **Freight** trains (`FreightLocomotive` + colored `ContainerFlatcar`s); verify `+25%` `TradeService` freight capacity bonus when running, clean multi-car 60 FPS motion, unobstructed `FreightLocomotive` Cab POV, and zero flag-OFF/v6 regressions. | Not run |
| 10-train JR fleet catalog & liveries | Open the **Rail Lines** drawer, choose each of the 10 JR models (`E235-0 Yamanote`, `E233-0 Chuo`, `E233-1000 Keihin`, `E235-1000 Yokosuka`, `323 Series Osaka Loop`, `E259 Airport Express`, `E353 Alpine Express`, `N700S Supreme`, `E5 Hayabusa`, `E6 Komachi`) from the grouped selector (`Commuter`, `Limited Express`, `Shinkansen` + two-tone swatch pills & top speed), spawn each on connected track, and verify: **N700S** Dual Supreme Wing nose + 3 cobalt-blue horizontal side stripes; **E235-0** lime-green perimeter front frame + vertical door stripes; **E235-1000** royal-blue & cream bands; **E233 Chuo/Keihin** & **323 Series** sloped fronts + twin upper headlamps; **E259** matte-black upper / pure-white lower / crimson nose cap & roof; **E353** alpine-white / matte-black mask / amethyst-violet waist stripe; **E5** Tokiwa green / pearl-white / Hayate pink wedge needle nose; **E6** Akane crimson / pearl-white / silver wedge needle nose; warm-white/red lamp swaps on reversal; hollow 4-seat `TrailerCar` doors; and unobstructed first-person **Cab POV** forward and reverse on all 5 nose styles. | Not run |
| Driver cockpit panels, bottom console & aviation windscreen HUD | Board any train as driver (`F`) in `Cab` mode; verify `RailDriverHud` is docked cleanly at **top-center** leaving the bottom 3D **JR glass-cockpit** console completely visible (light-grey composite side walls & ceiling liner, sun visor strip, wide matte glare-shield, **3 live LCDs**: `D-ATC SPEED`, `JR TIMS`, `ROUTE MONITOR`, left-hand T-bar Mascon handle, green Door Pilot Lamp, and red EB button), **Left/Right Cockpit Panels** clear of center, and the transparent **Aviation Windscreen HUD** scrolling speed tape up to `304–320 km/h` with speed-scaled FOV (`70°–88°`), subtle rail vibration, and peripheral speed streaks (`reducedMotion` disables them). Walk inside `TrailerCar` across **E235**, **E5**, and **N700S** to confirm JR moquette seats, white ceiling with LED cove strips, carpeted/tiled floor with yellow door thresholds, composite end bulkheads, and dual over-door LCDs. Toggle `View (V)` to `Orbit`/`Chase`/`Window` and confirm clean camera transitions. | Not run |
| Driver cockpit panels, bottom console & aviation windscreen HUD | Board any train as driver (`F`) in `Cab` mode; verify `RailDriverHud` is docked cleanly at **top-center** leaving the bottom 3D **JR glass-cockpit** console completely visible (light-grey composite side walls & ceiling liner, sun visor strip, wide matte glare-shield, **3 live LCDs**: `D-ATC SPEED`, `JR TIMS`, `ROUTE MONITOR`, left-hand T-bar Mascon handle, green Door Pilot Lamp, and red EB button), **Left/Right Cockpit Panels** clear of center, and the transparent **Aviation Windscreen HUD** scrolling speed tape up to `304–320 km/h` with speed-scaled FOV (`70°–88°`), subtle rail vibration, and peripheral speed streaks (`reducedMotion` disables them). Walk inside `TrailerCar` across **E235**, **E5**, and **N700S** to confirm JR moquette seats, white ceiling with LED cove strips, carpeted/tiled floor with yellow door thresholds, composite end bulkheads, and dual over-door LCDs. Toggle `View (V)` to `Orbit`/`Chase`/`Window` and confirm clean camera transitions. | Not run |

## Nighttime visibility & readability — Not run

| Check | Procedure | Result |
|---|---|---|
| Clear Night & Dusk/Dawn visibility | Let the cycle pass sunset (`17:00–19:00`), night (`22:00–02:00`), and dawn (`05:15–07:00`) in Clear weather; verify `Atmosphere` is cleared, terrain/roads/buildings remain clearly readable without turning pitch black, and `CityStreetLight`/`CityWindowGlow` glow cleanly in both **Manager** and **Citizen** modes. | Not run |
| Storm / Fog / Heavy Rain readability | Trigger **Fog**, **Storm**, or **Heavy Rain** at midday and at night; verify `Lighting.FogColor`, `FogStart`, `FogEnd` (`>= 650` day / `>= 950` night), and `ExposureCompensation` keep distant structures silhouetted and readable rather than blinding or pitching black. | Not run |
| Daytime lock (`dayNightEnabled = false`) | Toggle Day/Night off in Settings and verify `ClockTime` locks to `14.5` with clear daytime ambient lighting and night glow turned off. | Not run |

## Building scale and zoning preview

| Studio check | What to verify | Status |
| --- | --- | --- |
| Street-level scale | Walk past adjacent homes, shops, and factories in Citizen mode. Enter and exit the homes and shops. Check door height, yard space, and roadside paths. | Not run |
| Upper storeys | Grow or restore level 4 and 5 residential and commercial buildings. Check that upper-floor windows attach to the setback facade and adjacent lots leave a visible gap. | Not run |
| Zone brush | Drag across a local road, empty land, and existing lots in both directions. Compare the price to the actual charge. Verify pale lots grow after adding a local road, and that a highway gives no frontage. Repeat with touch confirmation. | Not run |
| Existing city | Open a private test copy with mixed zones and buildings. Confirm their positions, capacities, and balances survive save and reload. | Not run |

## Player-scale release checks

| Studio check | What to verify | Status |
| --- | --- | --- |
| Walk the streets | Use a default R15 avatar and a wider avatar. Walk a straight street, bend, and intersection. Cross curb seams, enter Citizen mode, and check that the spawn avoids traffic. Repeat after loading a saved city. | Not run |
| Use civic facilities | Check doorway, room, furniture and bench proportions at a home, shop, school, hospital and hotel. Walk up to the bus shelter, wait on its pad, and check roof clearance. | Not run |
| Traffic and boarding | Drive a car through an intersection and pass oncoming traffic. Observe buses and trucks on ordinary and elevated roads. Board a commuter and high-speed train at a platform and check clearance through the door and down the aisle. | Not run |

## NPC trips

| Studio check | What to verify | Status |
| --- | --- | --- |
| Walking and driving | Grow a populated road network with homes and businesses. Check that NPCs animate on connected sidewalks and drivers are visible through vehicle windows at normal quality. Delete a road and check that old walking routes clear. | Not run |
| Train trip | Connect two station platforms with a passenger service and link each platform to nearby sidewalks. With residents near one end and jobs or shops near the other, look for an NPC walking to a platform, waiting for the doors, riding to the other end, and walking away. | Not run |
| Train cleanup | Despawn a train with a rider and remove a station with an NPC waiting. Check that the figures clear and human players can still use the seats and board normally. | Not run |

## Neighborhood pilot

| Studio check | What to verify | Status |
| --- | --- | --- |
| Density | Paint detached homes and apartments on separate streets. Compare models, capacity, utilities and growth. Verify clearing an empty lot allows a different density, and save and reload each type alongside legacy residential lots. | Not run |
| Sample journeys | Connect homes and shops with sidewalks. Add a faster drive to more distant jobs. Build two passenger stations, a feeder bus to one, and shops near the other. Inspect a walk, a drive, and a bus-to-train transfer through the final walk. Delete the feeder road during a trip and inspect the reported failure or new route. | Not run |
| Traffic and Transit on phones | At 360 × 640 portrait and 640 × 360 landscape, open Traffic & Transit. Confirm scroll, overlay toggle, clear and close are inside the safe area and meet touch-target size. Change a road or add a stop and verify the diagnostics update. | Not run |
| Private release | Test guest permissions, save/rejoin, two clients on the same rail platform, and a larger city under MicroProfiler. | Not run |

## Better Streets, Smarter Trips

The local release suite exercises snapping, stop-to-signal changes and phase timing, a full curb with one space, and the change to three spaces after adding a lot. It covers the final walk, parking access loss, a bus-to-train transfer, and schema v4 reload with both a legacy tree and the new lot. The headless trip harness uses a small simulated street and mocked vehicle and rail movement.

A separate Rojo build with `ENABLE_STREETS_PILOT` disabled succeeded. The Traffic & Transit layout calculations fit the panel, scrolling area, and 44-pixel controls at 320 × 568, 360 × 640, and 640 × 360. Roblox rendering and touch behavior still need the device emulator checks below.

| Studio check | What to verify | Status |
| --- | --- | --- |
| Subdivision | Build detached homes, apartments, and shops around a local street, avenue, and pedestrian path. Extend from a road end and snap to a junction. Check touch confirmation, preview cost, blocked lots, and frontage gain or loss before placement or upgrade. | Not run |
| Queues and parking | Connect a feeder bus to a passenger station. Use a stop sign at a busy junction and inspect the waiting approach. Switch to a light and compare the Traffic & Transit baseline. Fill a curb space, add a lot near shops, and watch someone park and complete the walk. | Not run |
| Closures and saves | Remove a street while an NPC is driving to a full or newly disconnected lot. Verify rerouting or trip failure, space release, demolition, and save/rejoin with both old zoning and new parking. | Not run |
| Phone layouts | Open Traffic & Transit and the Roads drawer on 320×568 and 640×360 safe areas. Verify readable previews, scrollable readings, and touch controls. Repeat in a private server with two clients. | Not run |

## Player-Scale Streets & Living Neighborhoods

Local headless suites verify standard & wider R15 doorway/interior/shelter clearances (`tests/StreetVehicleScale.test.luau`, `tests/PlayerScaleRules.test.luau`), deterministic exterior decoration budgets (`tests/Architecture.test.luau`), lot/storey scaling (`tests/CityLotRules.test.luau`), distinct Local/Standard/Avenue/Pedestrian layouts with Avenue medians and approach-aligned crosswalks (`tests/StreetVehicleScale.test.luau`), 6 vehicle kits plus playable car lane fit and 90-degree Bezier turn swept envelopes (`tests/StreetVehicleScale.test.luau`), and feature-flagged `ENABLE_LIVING_NEIGHBORHOODS` dwell + return routines (`Walking`, `Driving + parking`, `Bus + train` / `Train + bus`, continuous inspectability while riding, and flag-off parity in `tests/LivingNeighborhoods.test.luau`, `tests/CitizenTrips.test.luau`, `tests/NeighborhoodTrips.test.luau`). Live Roblox Studio rendering, R15 character collisions, and multiplayer sessions require manual verification below.

`LivingNeighborhoods.test.luau` also checks walking continuously across several sidewalk cells, a stroll from the first occupied home, a visit that preserves its remaining time while paused, recovery when a bus fails to arrive or a train is removed, and six trips recovering from the same street change under the four-search budget.

| Studio / Multiplayer check | What to verify | Status |
| --- | --- | --- |
| Street-level neighborhood walk (standard & wider R15) | In Citizen mode (`M`) with both standard R15 and a wider supported R15 avatar, build a neighborhood with detached homes, apartments, commercial shops, and civic buildings along a Local street, Avenue, and Pedestrian path. Walk through every entrance and interior staircase/aisle, and cross a junction crosswalk checking curb seams, canopies, signage, balconies, and furniture clearance. | Not run |
| Scaled roads, vehicles & train boarding | Verify Compact, Sedan, Van, Truck, Bus, and Citizen-mode cars fit Local/Standard/Avenue lanes, pass oncoming traffic, turn 90-degree corners without clipping curbs or 14.4-stud buildings, park in oriented ParkingLot bays, dwell at BusStops, and board/exit trains cleanly at two connected stations. | Not run |
| Living NPC routines (`ENABLE_LIVING_NEIGHBORHOODS` ON vs OFF) | With `ENABLE_LIVING_NEIGHBORHOODS = true`, press `C` to inspect and live-track one NPC walking home → shop dwell → return home, one driving and parking → dwelling → driving home, and one transferring Bus → Train → shop dwell → Train → Bus home (including while riding). Verify flag `false` preserves arrival-only trips without dwell/return. | Not run |
| Resident movement and recovery | Watch a first resident walk along a connected street. In a larger neighborhood, follow several residents through sidewalk waypoints and remove a bus or train service while one waits. Verify movement, the reason shown in the inspector, and recovery along another connected route. Pause the city mid-visit and verify it resumes with time left. | Not run |
| Existing save & private multiplayer check | Load an existing saved neighborhood (schema v4/v5/v6) and verify zero misplaced buildings, blocked doors, clipped vehicles, or broken routes. Test a private multiplayer server with 2+ clients inspecting citizens, entering/exiting interiors, driving, and riding trains concurrently. | Not run |

## CS2-Style HUD, Info Views & Unified Economy Dashboard

Local headless checks verify `CityDashboardRules` (tax sentiment bands, tax/service steppers, cashflow shares, sorted factor extraction, and all 20 Info View metric summaries under both populated and empty states in `tests/CityDashboardRules.test.luau`). Live Roblox Studio layout, responsiveness, and remote persistence require verification below.

| Studio / Device check | What to verify | Status |
| --- | --- | --- |
| Full bottom construction dock | Open all 12 categories (`Select`, `Roads`, `Zoning`, `Power`, `Water`, `Services`, `Transit`, `Parks`, `Districts`, `Landmarks`, `Terrain`, `Bulldoze`) without needing a `"More tools"` submenu; verify `Undo`, `Redo`, and `Walk (M)` contextual header buttons and 44px touch targets on desktop and mobile (`360×640`, `640×360`). | Not run |
| Bottom-left RCI Demand + Rank & bottom-right CityPulse | Verify vertical R/C/I demand columns grow smoothly upward, clickable Rank pill opens the `Progression` tab, and bottom-right `CityPulse` expands/collapses cleanly without overlapping center city view or construction dock. | Not run |
| Left Info Views drawer & live legend (`I`) | Click `Info Views (I)` or press `I`; toggle all 20 views across Utilities, Mobility, Planning, Economy, Wellbeing, Services, and Environment; verify live citywide meter, 3-stop color legend, floating pill when drawer closes, and `Clear` button. | Not run |
| Tabbed City Economy panel | Click Treasury, Happiness, or City menu Budget/Economy/Milestones; test `-1/+1` tax steppers + `Apply Tax Rates`, `-10%/+10%` service funding + Utility meters, Specialization cards + Auto-Trade toggle, Emergency Bond button, and 10-tier Rank + Milestones list. | Not run |

## Character Scale & Building Proportions

Local headless checks verify `PlayerScaleRules.PLAYER_CHARACTER_SCALE = 0.72`, `PlayerScaleRules.scaledAvatarSize`, `fitsAvatar` doorway/interior/shelter clearances against both standard and wide `0.72x` R15 dimensions, matching ambient NPC height (`CITIZEN_BODY_HEIGHT + CITIZEN_HEAD_HEIGHT`), and raised building-to-character height ratios in `tests/StreetVehicleScale.test.luau`, `tests/CityLotRules.test.luau`, and `tests/PlayerScaleRules.test.luau`. Live Roblox Studio rendering and physics require manual verification below.

| Studio check | What to verify | Status |
| --- | --- | --- |
| Scaled R15 spawn & reload (`0.72x`) | Spawn and reset with standard R15 and wider R15 avatars (including accessories/appearance reload); confirm `CityCharacterScale = 0.72` applies without double-scaling and `WalkSpeed = 12.5` / `JumpPower = 42` feel grounded in Citizen mode (`M`) and while sprinting (`Shift`). | Not run |
| Building-to-character proportions | Walk past Level 1 detached homes, apartments, commercial shops, civic buildings, and the 2×2 Office Tower at street level; confirm doorways (`3.6 × 5.6`), shopfronts, roofs, and ambient NPCs read cleanly to scale beside the `0.72x` character. | Not run |
| Doorways, interiors & vehicle/train exits | Enter/exit homes, shops, and civic buildings (`F`), drive personal/fleet cars, and ride/exit trains; verify exit clearance box (`scaledAvatarSize(true)`) places the player cleanly outside doors and furniture heights match the `0.72x` character. | Not run |

## Cities: Skylines 2 Mechanics (Upgrades, Seasons, Dev Tree & Policies)

Local headless checks verify modular civic service upgrades across all 10 service kinds ([ServiceUpgradeRules.luau](file:///c:/Users/yuiin/Downloads/CitySimulator/src/shared/ServiceUpgradeRules.luau)), 60-day 4-season climate & temperature cycle ([CitySeasonRules.luau](file:///c:/Users/yuiin/Downloads/CitySimulator/src/shared/CitySeasonRules.luau)), 8-node prerequisite Development Tree & 5 Citywide Policies ([CityDevelopmentRules.luau](file:///c:/Users/yuiin/Downloads/CitySimulator/src/shared/CityDevelopmentRules.luau)), seasonal/policy `CityPulseRules` posts, and additive v4 save round-trip migration ([CitySkylines2Mechanics.test.luau](file:///c:/Users/yuiin/Downloads/CitySimulator/tests/CitySkylines2Mechanics.test.luau)). Live Roblox Studio visuals and multiplayer authority checks require verification below.

| Studio / Multiplayer check | What to verify | Status |
| --- | --- | --- |
| Modular civic upgrades | Place Fire Station, Hospital, School, and Waste Facility; click each with **Select**, install both wing and roof modular upgrades from the Inspector, confirm 3D wing annexes/helipad/watchtower appear immediately without clipping roads, and confirm coverage radius, capacity, and upkeep update in Services tab and save/reload. | Not run |
| 4-season weather & temperature | Watch TopBar Calendar display cycle across **Spring / Summer / Autumn / Winter** with diurnal `°C` swings; verify Winter turns precipitation into light snow flurries, seasonal tint stays crisp day and night, and tourism demand shifts by season. | Not run |
| Development Tree & Policies | Reach Rank 2+ to earn Development Points + one-time Rank-Up cash grant; open **City Economy -> Progression** to unlock `Priority Bus Lanes` and follow-up nodes (`Intermodal Rail Freight` blocked until prereq met); open **Policies** tab to toggle `Free Public Transit`, `High-Tech Housing`, and `Citywide Recycling`, confirming upkeep/demand/happiness/CityPulse reactions and host-only guest denial. | Not run |


## Expanded policies, tech nodes and seasonal events

Local headless checks cover the 12-node tech tree, 8 citywide policies, Earthquake/Heatwave/Cold Snap/Blackout rules (`tests/CitySkylines2Mechanics.test.luau`), 10 zone-building looks per category, 12-train fleet (`tests/RailModelRules.test.luau`), and milestone onboarding hints (`tests/FirstCityRules.test.luau`). Studio checks below remain **Not run**.

| Studio check | What to verify | Status |
| --- | --- | --- |
| Seasonal events & HUD pill | In any season after day 120, watch for Minor Earthquake / Heatwave / Cold Snap / Rolling Blackout notices, active HUD pill below TopBar, tremor/flood markers, reduced building activity + happiness delta, and full recovery when cleared. | Not run |
| New policies and nodes | Toggle Green Spaces, Night Economy and Energy Saver; unlock the four tier-3 nodes; confirm upkeep, demand and the CityPulse unspent-points tip. | Not run |
| Expanded buildings, 12 trains & hints | Grow Residential/Commercial/Industrial buildings across all 10 looks (skylight flat roofs, varied awnings, crown spires, sawtooth monitors); spawn Bayliner 400 and Vista 900 in Rail Lines; open Next move / Factors to confirm contextual onboarding tips. | Not run |

## Living Districts & Local Economy

`LocalEconomy.test.luau` runs district painting, the delivery service, road pathfinding, and traffic movement on a 16-stud neighborhood graph with an arterial, detour, detached home, apartments, industry, a shop, and a nearby transit stop. The Market district started with 0 units on shelves and a 2-tick restock wait under its daytime rule at night. After switching to all hours, one van delivered 8 units, the shop sold 1, and the measured stock rose to 7 with a 0-tick wait. The harness also checks a van that waits at a district boundary until morning, a closure with a usable detour, a closure that returns all 8 units to the producer, and a curb policy changing eligible supply from 0 to 5 without closing a parking lot. The save validator covers old schema v4 boundaries and new policy and stock rows under the same schema.

The release script compiled 130 source files, passed all 32 Lune suites, verified both listing PNGs, and rebuilt `CitySimulator.rbxlx`. A separate Rojo build with `ENABLE_LOCAL_ECONOMY = false` also succeeded. Studio Play Solo reached the title menu and created a temporary city. Desktop district creation, paint, draft policies, applying both policies, and the before/after panel worked. On the landscape iPhone 7 preset (667 × 375), the panel fit inside the safe area, scrolled to both policies, and confirmed reversing the delivery policy.

| Studio check | What to verify | Status |
| --- | --- | --- |
| Sample district | Use Districts to paint a rectangle over a detached home, apartments, an arterial, and a shop. Connect a staffed producer and an active bus route. Inspect the district and shop. Check transit proximity, occupied buildings, jobs, and reported stock against the map. | Not run |
| Targeted change | At night, set daytime deliveries and wait for the shop to run low. Preview and apply all hours. Check the waiting notice, the before/after readings, and the arrival of a van. Repeat with the curb policy and inspect a citizen choosing a lot, walking farther, or switching mode. | Not run |
| Closure and saves | Delete a road ahead of a van and observe a detour. Remove all alternatives and verify the reason and returned stock. Reload an older city and a city saved with both policies. Save during a delivery and check that rejoining returns in-flight goods to their producer. | Not run |
| Phone and multiplayer | Verify brush confirmation in both orientations, small-device layout, and 44-pixel controls. In a private two-client test, check independent district brush selections and confirm guests cannot apply policies. | Landscape policy panel verified at 667 × 375. Touch brush, smaller or portrait screens, and multiplayer pending. |
| Performance | Profile dispatch in a large city. Verify a maximum of four local delivery vehicles and six new dispatch searches per simulation tick. Check the DataStore size with existing large-city fixtures and local inventories. | Not run |

## Junction turn rules

The Lune traffic fixture verifies that a no-left rule changes a two-link trip to four links and reroutes a moving car. Closing the only legal detour reports no path. The fixture checks no-right, clearing a restriction, the old behavior with the flag off, and a stop sign coexisting with a saved restriction. The validator verifies an ordinary v4 save with the same equipment and restriction.

| Studio check | What to verify | Status |
| --- | --- | --- |
| Turn rules on mouse and touch | Inspect a three-way or four-way junction. Apply No Left Turns and No Right Turns, then Allow All Turns. Verify the selected rule, existing traffic control, and phone scroll layout. | Not run |
| Bus and truck reroute | Send a bus route and an industrial delivery through the junction. Apply a restriction during the trip. Compare detours, junction queues, and trips before and after. Remove the only bypass and confirm the bus warning and return of undeliverable goods. | Not run |
| Private permissions and reload | Have the host allow and revoke guest building. Verify that junction edits follow build permission and that restarting restores the rule alongside its signal or stop sign. | Not run |

## Release HUD polish

Local layout tests cover the compact HUD at 320 and 667 pixels and wider layouts at 820, 1024, and 1280 pixels. Check the viewport and controls in Studio before public release.

| Studio check | What to verify | Status |
| --- | --- | --- |
| City bar and construction tray | On a phone, check that treasury, residents, and day/speed stay visible. Open the City menu for save status and other metrics. Verify the construction tray retains its title and that Undo, Redo, Walk, Help, and Close remain reachable. | Not run on this build |
| Traffic report to junction | In a neighborhood with queues, choose **Inspect busiest road** in Traffic & Transit. Verify that the camera and inspector point to the same road. Change a turn rule and compare the before/after readings. | Not run on this build |

## Public lobby and private city servers

The current local release check compiled 143 Luau files, passed all 45 suites, rebuilt the place with Rojo, and verified the listing icon and thumbnail. Roblox Studio did not open a testable window for this build.

`LobbyQueue.test.luau` exercises the routing rules (`isLobby`, FIFO ordering, queue position, stage counts) and `PublicLobbyService` / `LobbyPlaza` with mocked Roblox signals and teleports. It checks all 4 plaza spawns, the pavilion, Grand Fountain, Grand Central Terminal + Departure Board, 4 Departure Gates with `QueuePrompt`, the 6 plaza landmark buildings, water, lighting, and model budget (`<= 550`), along with FIFO order, live `CityLobbyPosition` / `Connecting` attributes, cancellation, a separate reservation request for each player, disconnect cleanup, timeout, retry after a failed teleport, and late-callback rejection.

`LivingNeighborhoods.test.luau` checks home-to-destination walking, adjacent lots sharing road frontage, a school visit, park recreation, a neighborhood stroll, a reroute after a connection changes, and a trip that stops when the destination becomes unreachable. It also exercises driving, parking, a bus-to-train transfer and the reverse trip, and flag-off behavior.

| Check | Expected behavior | Status |
| --- | --- | --- |
| Studio lobby preview | With `ENABLE_STUDIO_LOBBY_PREVIEW = true` in a local test copy, spawn in Grand Plaza, walk past Grand Fountain and the 6 flanking buildings to Grand Central Terminal, check Departure Board live text, trigger a Departure Gate `QueuePrompt`, collapse/reopen the queue HUD card, and check phone safe-area layout. | Not run |
| Two public lobby users | In an isolated published test experience, join the same lobby with two test accounts. Walk into Departure Gates or ready up via UI; verify live `DepartureBoard`, overhead status badge, queue position `#1`/`#2`, separate reserved server IDs, and one player per city. | Not run |
| Co-op guest arrives first | Start a party and have the guest enter ahead of a slow host. Verify the guest can refresh or return to the lobby, and the arriving party host still chooses a city slot. Repeat with a missing host and confirm a guest can choose their own slot after the 30-second grace period. | Arrival rules passed in Lune. Published transfer pending. |
| Two-way Return to Lobby | From both the City Title Menu and in-game **City menu -> Lobby** in a published private city server, save automatically for the host and return cleanly to Grand Plaza lobby without losing city progress. | Not run |
| Delayed lobby transfer failure | Surface a failure after the transfer request starts. Verify the saved-city confirmation reflects a successful save, the retry opens a new attempt, and callbacks from a previous attempt are ignored. Repeat from the title screen and during play. | Attempt matching and save messages passed in Lune. Published transfer pending. |
| Slot save and rejoin | In a reserved server, create or load a city, build, and save. Leave and rejoin through the lobby. Ready up again and verify the same slot and saved construction load in the new private server. | Not run |
