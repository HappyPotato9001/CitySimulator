# Remote Security & Authority Audit

Complete static audit of every `RemoteFunction` (58) and `RemoteEvent` (11) defined in `src/shared/Remotes.luau` and bound in `src/server/init.server.luau`. Runtime Studio multiplayer & fuzz testing remains **Not run** (`TEST_PLAN.md` `REM-1`).

## Global Guards Applied Before Every Inbound Handler
- **Rate limit (`rateOk`)**: Global per-player token bucket (`30` burst / `15/s` refill) + per-remote token bucket (`AircraftInput`: burst `24` / refill `20/s`; `RequestManualSave`: burst `1` / refill `0.1/s` = 10s cooldown; `EnterInterior`/`ExitInterior`: burst `3` / refill `2/s` via `InteriorRules.consume`, separate buckets; all others: burst `5` / refill `3/s`). Cleared on `PlayerRemoving`.
- **Recursive payload gate (`safeRemoteArgs`)**: Rejects `NaN`, `±inf`, numbers `|v| > 1e9`, strings `> 256` bytes, table keys `> 128` bytes or non-string/number, table depth `> 8`, table size `> 4096`, total argument tree nodes `> 10000`, and unsupported userdata/functions/threads.
- **Session, readiness & permission gate (`bindRF`)**: Blocks non-`READ_ONLY_AFTER_HOST_LEAVE` remotes when host left (`sessionEnded`); enforces owner-only by default unless explicitly listed in `SLOT_MENU_ACTIONS`, `GUEST_READ_ONLY`, `GUEST_PLAYER_ACTIONS`, or `GUEST_BUILD_ACTIONS` (when `guestBuildAllowed == true`); fails closed if `SaveDataService` is unavailable; centrally enforces `worldGate()` (`SimulationService.isWorldReady()`) on every remote outside `PRE_READY_ALLOWED` (slot menu, read-only queries, `ExitVehicle`, `ExitInterior`, `SetGameplayMode`).

## Complete Audit Table — Inbound RemoteFunctions (58)

| # | Remote | Type / Range / NaN-Inf / Bounds Validation | Permission | Rate Limit |
|---|---|---|---|---|
| 1 | `PlaceRoad` | `safeRemoteArgs`; `startX/Z, endX/Z: number`; optional `roadType: string`, `waypoints: table` (<=32 pts, each `{x,z: number}` in map bounds); `MAX_ROAD_LENGTH_CELLS`, cost & collision checks (`RoadService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 2 | `UpgradeRoad` | `safeRemoteArgs`; `x, z: number`, `toType: string`; road exists & `RoadCatalog.canUpgrade` + cost (`RoadService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 3 | `SetRoadType` | `safeRemoteArgs`; `roadType: string` in `RoadCatalog.TYPES` | Owner or guest-build | Global + per-remote |
| 4 | `PlaceTrafficControl` | `safeRemoteArgs`; `kind: "TrafficLight"|"StopSign"`, `x, z: number` on valid road/intersection (`TrafficControlService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 5 | `ModifyTerrain` | `safeRemoteArgs`; `mode` allowlist (`Raise|Lower|Flatten|Level|Smooth`), `x, z: number`, optional clamped `radius`/`strength`, map bounds & height bounds (`TerrainService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 6 | `PlaceZone` | `safeRemoteArgs`; `minX/Z, maxX/Z: number`, `zoneType: string` allowlist, map bounds & selection cap (`ZoningService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 7 | `Bulldoze` | `safeRemoteArgs`; `x, z: number`, map bounds (`BulldozeService`); evacuates interiors before building removal | Owner or guest-build + `worldGate` | Global + per-remote |
| 8 | `PlaceUtilityLine` | `safeRemoteArgs`; `kind: string` allowlist, `startX/Z, endX/Z: number`, map bounds, `MAX_CONDUIT_LENGTH`, cost (`UtilityService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 9 | `PlaceUtilityFacility` | `safeRemoteArgs`; `kind: string` in `UtilityConfig.FACILITIES`, `x, z: number`, footprint bounds & cost (`UtilityService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 10 | `PlaceBusStop` | `safeRemoteArgs`; `x, z: number`, map bounds, road adjacency & `MAX_BUS_STOPS` (`TransitService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 11 | `CreateBusRoute` | `safeRemoteArgs`; `stopIds: table` of valid stop strings (`<= MAX_STOPS_PER_ROUTE`), optional `name: string` fail-closed `TextService` filtered (`<=32` chars), `MAX_BUS_ROUTES` (`TransitService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 12 | `DeleteBusRoute` | `safeRemoteArgs`; `routeId: string` existing route (`TransitService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 13 | `SetTaxRates` | `safeRemoteArgs`; `r, c, i: number`; clamped to `[TAX_RATE_MIN, TAX_RATE_MAX]` (`EconomyService`) | Owner only | Global + per-remote |
| 14 | `QuerySelection` | `safeRemoteArgs`; `x, z: number`, map bounds (`SimulationService`) | Read-only (host/guest/post-leave) | Global + per-remote |
| 15 | `RequestState` | `safeRemoteArgs`; no payload args | Read-only (host/guest/post-leave) | Global + per-remote |
| 16 | `RequestSaveStatus` | `safeRemoteArgs`; no payload args | Read-only (host/guest/post-leave) | Global + per-remote |
| 17 | `RequestSlotIndex` | `safeRemoteArgs`; no payload args; server binds to `player.UserId` | Slot menu (`SLOT_MENU_ACTIONS`) | Global + per-remote |
| 18 | `SelectCitySlot` | `safeRemoteArgs`; `slot: int 1..3`, `action: "Load"|"New"`; lease + index + `copying`/`conflict` fail-closed (`SaveDataService`) | Lobby host only (`SLOT_MENU_ACTIONS`) | Global + per-remote |
| 19 | `DeleteCitySlot` | `safeRemoteArgs`; `slot: int 1..3`, `typedName: string <= 80`, `TextService` filtered match vs slot name, lease + verified backup + conditional `UpdateAsync` tombstone (`SaveDataService`) | Lobby host only (`SLOT_MENU_ACTIONS`) | Global + per-remote |
| 20 | `RequestManualSave` | `safeRemoteArgs`; no payload args; requires `loadSucceeded`, `worldGate` & active lease | Owner only + `worldGate` | Global + 1 burst / 0.1/s (10s cooldown) |
| 21 | `SetPlayerSettings` | `safeRemoteArgs`; `settings: table`; explicit per-key type check & numeric clamps (`cameraSpeed 0.5..2`, `maxVehicleVisuals 10..200`, `tutorialStep`, `visualQuality 1..3`) | Owner only | Global + per-remote |
| 22 | `SetGuestBuildPermission` | `safeRemoteArgs`; `allowed: boolean` | Owner only | Global + per-remote |
| 23 | `SetTutorialProgress` | `safeRemoteArgs`; `step: int 0..#TUTORIAL_STEPS`, `complete/skipped: boolean`, world-state verification via `FirstCityRules` | Owner only | Global + per-remote |
| 24 | `RequestMilestones` | `safeRemoteArgs`; no payload args | Read-only (host/guest/post-leave) | Global + per-remote |
| 25 | `SetCityName` | `safeRemoteArgs`; `name: string` (`<=40` UTF-8 chars) fail-closed `TextService` filtered (`TextFilteringService`) | Owner only | Global + per-remote |
| 26 | `PlaceCivic` | `safeRemoteArgs`; `kind: string` in `ServiceConfig.CIVIC`, `x, z: number`, map bounds & cost (`PublicServiceService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 27 | `SetServiceBudgets` | `safeRemoteArgs`; `budgets: table`, per-key numeric check clamped to `[BUDGET_MIN, BUDGET_MAX]` (`PublicServiceService`) | Owner only | Global + per-remote |
| 28 | `CreateDistrict` | `safeRemoteArgs`; optional `name: string` (`<=32` chars) fail-closed `TextService` filtered; `MAX_DISTRICTS` (`DistrictService`) | Owner or guest-build | Global + per-remote |
| 29 | `PaintDistrict` | `safeRemoteArgs`; `cells: table` (`<= DISTRICT_PAINT_MAX`), each element `{x,z: number}` validated in-bounds; optional `erase: boolean`; `MAX_DISTRICT_CELLS` (`DistrictService`) | Owner or guest-build | Global + per-remote |
| 30 | `SetDistrictPolicies` | `safeRemoteArgs`; `districtId: string`, `policies: table`; numeric tax adjustments clamped to `[TAX_POLICY_MIN, TAX_POLICY_MAX]`, `ArchTheme` allowlist (`DistrictService`) | Owner only | Global + per-remote |
| 31 | `RenameDistrict` | `safeRemoteArgs`; `districtId: string`, `name: string` (`<=32` chars) fail-closed `TextService` filtered (`DistrictService`) | Owner only | Global + per-remote |
| 32 | `DeleteDistrict` | `safeRemoteArgs`; `districtId: string` (`DistrictService`) | Owner only | Global + per-remote |
| 33 | `SetActiveDistrict` | `safeRemoteArgs`; optional `districtId: string` existing district (`DistrictService`) | Owner only | Global + per-remote |
| 34 | `PlaceAttraction` | `safeRemoteArgs`; `kind: string` in `EconomyConfig.ATTRACTIONS`, `x, z: number`, map bounds & cost (`TourismService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 35 | `PlaceRegionalGate` | `safeRemoteArgs`; `x, z: number`, map bounds, edge road & cap (`TradeService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 36 | `SetSpecialization` | `safeRemoteArgs`; `spec: string` in `EconomyConfig.SPECIALIZATIONS` (`EconomicPolicyService`) | Owner only | Global + per-remote |
| 37 | `SetAutoTrade` | `safeRemoteArgs`; `enabled: boolean` (`TradeService`) | Owner only | Global + per-remote |
| 38 | `SetWeather` | `safeRemoteArgs`; optional `weatherId: string` allowlist (`Auto` or `VisualConfig.WEATHER`) (`EnvironmentService`) | Owner only | Global + per-remote |
| 39 | `RebuildStreetFurniture` | `safeRemoteArgs`; no payload args (`StreetFurnitureService`) | Owner only | Global + per-remote |
| 40 | `SetGameplayMode` | `safeRemoteArgs`; `mode: string` in `GameplayModeConfig.MODES`; exits interior/vehicle first (`GameplayModeService`) | Player-local (host/guest/post-leave) | Global + per-remote |
| 41 | `EnterVehicle` | `safeRemoteArgs`; `vehicleId: string` (`1..64` chars), proximity, vehicle exists & unoccupied (`PlayableVehicleService`) | Player-local (host/guest) | Global + per-remote |
| 42 | `ExitVehicle` | `safeRemoteArgs`; no payload args (`PlayableVehicleService`) | Player-local (host/guest/post-leave) | Global + per-remote |
| 43 | `EnterInterior` | `safeRemoteArgs`; 0 extra args, `buildingId: string` (`1..128` chars), Citizen mode, not seated, valid enterable building & flag, distance/frontage (`canReach`, NaN/inf safe), not inside, room/occupant caps (`InteriorService`) | Player-local (host/guest) + `worldGate` | Global + `InteriorRules` (3 burst, 2/s) |
| 44 | `ExitInterior` | `safeRemoteArgs`; 0 extra args (`InteriorService`) | Player-local (host/guest/post-leave) | Global + `InteriorRules` (3 burst, 2/s) |
| 45 | `RequestNearestVehicle` | `safeRemoteArgs`; optional `target: string` allowlist (`Any|Drive|Fly`) (`PlayableVehicleService`) | Read-only (host/guest/post-leave) | Global + per-remote |
| 46 | `QueryCitizen` | `safeRemoteArgs`; optional `citizenId: string` (`CitizenPresentationService`) | Read-only (host/guest/post-leave) | Global + per-remote |
| 47 | `PurchaseVehicle` | `safeRemoteArgs`; no payload args; server price & `MAX_PERSONAL_CARS` cap (`PlayableVehicleService`) | Owner only | Global + per-remote |
| 48 | `RecoverVehicle` | `safeRemoteArgs`; optional `vehicleId: string`; server fee & ownership (`PlayableVehicleService`) | Owner only + `worldReady` | Global + per-remote |
| 49 | `RequestGarageInfo` | `safeRemoteArgs`; no payload args (`PlayableVehicleService`) | Read-only (host/guest/post-leave) | Global + per-remote |
| 50 | `UndoConstruction` | `safeRemoteArgs`; no payload args (`ConstructionHistoryService`; cleared on large building place/demolish) | Owner only + `worldGate` | Global + per-remote |
| 51 | `RedoConstruction` | `safeRemoteArgs`; no payload args (`ConstructionHistoryService`) | Owner only + `worldGate` | Global + per-remote |
| 52 | `GetConstructionHistory` | `safeRemoteArgs`; no payload args | Read-only (host/guest/post-leave) | Global + per-remote |
| 53 | `PlaceMegaProject` | `safeRemoteArgs`; `kind: string` in `MegaProjectConfig.PROJECTS`, `x, z: number`, footprint, `MAX_ACTIVE` (12) & total `<=24` cap, cost (`MegaProjectService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 54 | `PlaceOfficeTower` | `safeRemoteArgs`; `x, z, rotation: int`, map bounds, `ENABLE_LARGE_BUILDINGS` flag, 2×2 Commercial & frontage (`LargeBuildingRules`, `BuildingService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 55 | `PlaceTree` | `safeRemoteArgs`; `x, z: number`, map bounds, `MAX_TREES` (2500) cap, cost (`LandscapingService`) | Owner or guest-build + `worldGate` | Global + per-remote |
| 56 | `DismissCityEvent` | `safeRemoteArgs`; `eventId: string` (`CityEventService`) | Owner only | Global + per-remote |
| 57 | `ClaimGoal` | `safeRemoteArgs`; `goalId: string`; verified once-only against live city state (`GoalService`) | Owner only + `worldGate` | Global + per-remote |
| 58 | `RequestEventCenter` | `safeRemoteArgs`; no payload args | Read-only (host/guest/post-leave) | Global + per-remote |

## Complete Audit Table — RemoteEvents (11)

| # | Remote | Direction | Validation | Permission | Rate Limit |
|---|---|---|---|---|---|
| 1 | `SetSimSpeed` | Client → Server | `safeRemoteArgs`, finite `number` clamped `0..3`; blocked when `isSessionEnded()` or `not isWorldReady()` | Owner only + `worldReady` | Global + per-remote |
| 2 | `AircraftInput` | Client → Server | `safeRemoteArgs`, 5 finite numbers clamped `-1..1`; ignored unless seated in aircraft; blocked if `sessionEnded` | Occupied pilot only | Global + 24 burst / 20/s |
| 3 | `SetTool` | Client → Server | `safeRemoteArgs`, `string <= 32` bytes; no server mutation | Client state no-op | Global + per-remote |
| 4 | `SetUtilityOverlay` | Client → Server | `safeRemoteArgs`, `string <= 32` bytes; no server mutation | Client state no-op | Global + per-remote |
| 5 | `EconomyUpdated` | Server → Client | Server-only broadcast | N/A (outbound) | N/A |
| 6 | `CityStateUpdated` | Server → Client | Server-only broadcast | N/A (outbound) | N/A |
| 7 | `Notify` | Server → Client | Server-only broadcast | N/A (outbound) | N/A |
| 8 | `SaveStatusUpdated` | Server → Client | Server-only broadcast | N/A (outbound) | N/A |
| 9 | `MilestoneUnlocked` | Server → Client | Server-only broadcast | N/A (outbound) | N/A |
| 10 | `EnvironmentUpdated` | Server → Client | Server-only broadcast | N/A (outbound) | N/A |
| 11 | `GameplayModeChanged` | Server → Client | Server-only broadcast | N/A (outbound) | N/A |

## Server Authority & Hard Caps Confirmed
- **Single source of truth**: No remote allows a client to pass money, prices, population, or save blobs. All costs, refunds, taxes, population, and jobs are computed server-side (`EconomyService`, `BuildingService`, `SaveDataService`).
- **Parts & static visuals**: `LargeBuildingRules.EXTERIOR_PART_BUDGET = 24` (asserted per tower; actual 23 Parts); `FacadeStyle.BUDGETS` single-cell LOD budgets (`12..34` Low / `18..118` Med–High when `ENABLE_FACADE_STYLES = true`); bounded procedural interiors (`InteriorRoom.luau`) with hard server caps of 3 active rooms / 8 occupants (Low tier: 1 room / 4 occupants); street furniture capped per quality tier (`40/50/0` Low, `120/180/60` Med, `160/240/80` High lights/trees/benches); landscaping capped at `MAX_TREES = 2500`.
- **Vehicles**: Traffic simulation capped at `TrafficConfig.MAX_ACTIVE_VEHICLES = 80`, pooled visuals capped per tier (`VEHICLE_VISUAL_LOW = 30`, `MED = 60`, `HIGH = 80`), `MAX_BUSES_PER_ROUTE = 4`, `MAX_BUS_ROUTES = 50`; playable vehicles capped at `MAX_CARS_PER_CITY = 6`, `MAX_PERSONAL_CARS = 2` per player.
- **Pedestrians**: `CitizenPresentationService` capped by quality tier (`PED_MAX_LOW = 15`, `PED_MAX_MED = 40`, `PED_MAX_HIGH = 55`).
- **Mega-projects**: `MegaProjectService` enforces `MAX_ACTIVE = 12` concurrent active AND `total <= 24` total (matching `SaveValidator` save cap).
