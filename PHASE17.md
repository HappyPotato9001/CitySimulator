# Phase 17 — Stability, Remote Safety & Release Readiness

## Source audit (before changes)

The audit read `README.md`, `PHASE10.md`–`PHASE16.md`, and the Rojo source tree. Runtime behavior was not claimed from Studio.

| Severity | Finding | Resolution / remaining status |
|---|---|---|
| **High** | `AircraftInput` did not match its client payload: the client sent five numeric arguments, while the server accepted one payload and called a nonexistent `PlayableVehicleService.aircraftInput` method inside a swallowed `pcall`. Flight controls therefore silently failed. | Fixed: server validates five finite numbers and calls existing `setAircraftInput`; client now sends at 20 Hz. |
| **High** | Remote hardening was uneven. Some endpoints had only a shared 50 ms check and other handlers had no check; nested/oversized values could reach services. `SetPlayerSettings` copied the client table directly into persistent state. | Fixed: all RemoteFunctions use per-player global and per-endpoint token buckets plus bounded recursive argument checks. Inbound RemoteEvents are rate-limited and validate their arguments; aircraft input allows 20 Hz. Settings are copied from a validated field whitelist and clamped. Tutorial progress is bounded to the actual step list. Player buckets are cleared on leave. |
| **High** | On host departure the old save was flushed, then the next guest's separate city was loaded into the same server, replacing the shared world. | Fixed per selected session policy: save the host city, freeze the shared world read-only, and do not load any guest save into the old server. A later join receives an ended-session status. |
| **Medium** | Furniture rebuilding clears and recreates detail Parts across the road network. Building and road visuals scale with placed cells, and buildings do not have full distance-based detail culling. Large cities can create Part-count and rebuild-time spikes. | Still a performance risk. Vehicle and pedestrian simulation use centralized Heartbeat loops; AI traffic has an 80-vehicle cap and pedestrian visuals use a pooled quality cap. Test with a large city and profile in Studio. |
| **Medium** | Several controllers use RenderStepped/Heartbeat connections. They are centralized rather than one script per agent; the client bootstrap initializes once, and vehicle, interior, gameplay-mode, and pedestrian systems contain leave/cleanup paths. | No additional leak was confirmed by static review. Confirm connection and Part counts during a long Studio session and repeated respawns. |
| **Low** | README title said Phases 1–14 despite Phase 15 and 16 documents. `LegacyToolHosts` remains as a hidden 1×1 compatibility folder alongside the primary dock. | README now says Phases 1–17. Legacy host is documented as compatibility code; removing it needs a Studio regression pass. |
| **Coverage** | 64 remotes are declared (53 RemoteFunctions, 11 RemoteEvents). Each is created by `Remotes.initServer` and exposed by `Remotes.getClient`; every RemoteFunction has a server binding, inbound events have handlers, and outbound events have server emitters. | Source cross-check passed; client references no undeclared remotes. Seven RemoteEvents are outbound notifications/state updates, so they correctly have no `OnServerEvent` handler. |

## Changes implemented

- Added a per-player global token bucket (30 requests/second sustained, burst 60) and per-remote buckets (3 requests/second sustained, burst 5). `AircraftInput` is separately capped at 20 updates/second with a burst of 24.
- Added a common RemoteFunction argument-tree bound: rejects NaN/infinity, numbers outside ±1,000,000,000, strings longer than 256 bytes, keys longer than 128 bytes, nesting deeper than 8, tables with more than 4,096 entries, and total argument trees over 10,000 values. Endpoint handlers/services also check action-specific types, ownership, identifiers, and map cells.
- Fixed the flight input event contract and throttled the client sender to 20 Hz.
- Added a “WHY?” panel to the demand HUD using existing `demandReasons` and `demandFactors` from the live city snapshot.
- Tutorial “Next” now checks actual camera interaction, road/zone/building state, budget panel use, utility connections, bus routes, and a successful clean save before advancing. Tutorial indices and save schema are unchanged.
- Host departure now attempts the host save, ends the city session, pauses simulation/environment/traffic/pedestrians, releases any remaining vehicle occupants, and leaves the replicated city read-only for remaining players. It does not load or overwrite a guest's separate save. If the final save fails, the last successful save remains intact and the current server is still frozen.
- Updated README and the publication checklist for the release behavior.

## Files created / modified

**Created:** `PHASE17.md`.

**Modified:**

- `src/server/init.server.luau` — remote validation/rate limits, aircraft input contract, ended-session mutation gate.
- `src/server/Services/SaveDataService.luau` — host departure session close and status.
- `src/client/Controllers/GameplayModeController.luau` — 20 Hz aircraft input sender.
- `src/client/Controllers/CameraController.luau` — camera interaction signal for tutorial verification.
- `src/client/Controllers/UIController.luau` — verified tutorial progression and demand “WHY?” panel.
- `README.md`, `PUBLISHING.md` — release notes/checklist and phase index.

**New remotes:** None.

## Save compatibility

- Save schema remains **v4**; no fields were added or removed.
- Existing tutorial step values retain their current meaning. No migration is required.
- Host departure writes through the existing save system and lock. No guest's save key is used for the closing session.
- A failed final save leaves the last successful DataStore value untouched. Unsaved changes since that save can be lost when the host leaves.

## Roblox Studio setup

1. Build/open `CitySimulator.rbxlx` or run Rojo Live Sync.
2. For cloud save tests, use a separate published test experience with **Enable Studio Access to API Services** enabled. Do not connect destructive save tests to production player data.
3. Use **Start Server** with two clients for the host/guest tests below. No manual RemoteEvents or imported assets are required.

## Studio manual test checklist

1. **Boot:** Play Solo; confirm the map, `CityRemotes`, loading overlay, and one `CityHUD` appear. Check server/client Output for errors and warnings.
2. **Fresh and old saves:** In the test experience, start a new city, place roads/zones, save, and rejoin. Also load a known pre-v4 save in a disposable test key and confirm migration. Inject a failed/corrupt load and verify it does not overwrite the last valid save.
3. **Host/guest:** Start Server with two clients. Confirm guest can build. Leave as host; confirm save status reports the closed session, sim pauses, guest mutations are rejected, and no guest save loads into the old server. Rejoin a new server and verify host city data. Repeat with an injected save failure and confirm the previous good save remains.
4. **Remote safety:** Use Studio test code to send NaN, infinity, oversized strings/tables, deeply nested tables, invalid enums, and out-of-bounds cells. Confirm rejected calls do not mutate money/world and Output has no unhandled errors. Confirm normal inputs remain usable.
5. **Flight:** Enter a plane/helicopter; test forward/reverse, yaw, pitch, roll, ascend/descend, then exit. Confirm controls respond smoothly and no per-frame RemoteEvent spam.
6. **Tutorial:** Start/replay it. Press Next without completing a step and confirm it stays on that step. Complete each action and confirm it advances from live state; confirm guest does not receive host tutorial persistence.
7. **Growth explanation:** Open **WHY?**, confirm reasons and top factors update after zoning, utility, employment, and tax changes. Close it and check it does not block other panels.
8. **Desktop/mobile:** Test Manager/Citizen/Drive/Fly, construction dock, demand panel, tutorial, settings, inspection, touch targets, and viewport resizing on a phone-sized device/emulator.
9. **Long session/performance:** Build a large road grid and many buildings; profile Part count, memory, Heartbeat time, furniture rebuild spikes, repeated respawns, and player leave cleanup.
10. **Release:** Confirm icon, thumbnails, description, supported devices, player cap, private-server behavior, and DataStore policy in Creator Dashboard before making the experience public.

## Tests actually performed

| Check | Result |
|---|---|
| `rojo build default.project.json -o CitySimulator.rbxlx` after each code batch | **Passed** (all build commands exited successfully) |
| `git diff --check` | **Passed** |
| Remote declaration/creation/client/server coverage cross-check | **Passed**: 64 declarations; no undeclared client remote references; inbound and outbound event patterns accounted for |
| Source review of save load failure, lock, and host departure paths | **Reviewed**; no live DataStore behavior asserted |
| Roblox Studio Play Solo / Start Server multiplayer | **Not run** |
| DataStore round-trip, migration, lock contention, injected failure | **Not run** |
| Mobile device/emulator and long-city profiling | **Not run** |
| Static Luau analyzer/type checker | **Not run**; Rojo build checks project serialization, not runtime semantics |

## Known limitations and Phase 18 recommendation

- This workspace cannot prove Studio runtime, cloud DataStore, multiplayer, or mobile behavior; those checks remain mandatory before public release.
- If a host's final save fails, unsaved changes can be lost when the server ends; the prior good save is preserved.
- Curved roads, saved personal cars, saved active-goal progress/history, and adaptive visual LOD remain unimplemented. Schema v4 remains unchanged in this phase.
- The supplied Cities: Skylines reference images are only used by the separate HTML review mock. No licensed icon pack was supplied, so its text abbreviations remain placeholders; no HTML art was imported into Roblox.
- **Recommended Phase 18:** add optional v4-compatible personal vehicle ownership persistence and bounded goal/history data, with a focused save validator/migration pass and two-client Studio verification before adding curved-road geometry.
