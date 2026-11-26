# Remote security review

Static review of `src/shared/Remotes.luau` and server bindings in `src/server/init.server.luau`. This is not a runtime fuzz test. Every client-to-server binding uses a per-player `rateOk` limit and `safeRemoteArgs` recursive type/size/depth validation before its handler; RemoteFunctions also apply the host/guest/session gate. Service/domain checks listed below are additional guards.

| Inbound remotes | Permission and validation found |
|---|---|
| `PlaceRoad`, `UpgradeRoad`, `SetRoadType`, `PlaceTrafficControl`, `ModifyTerrain`, `PlaceZone`, `Bulldoze` | Owner by default; host may enable guest construction for the build-action subset. World readiness checked by the mutation handlers. Services validate map bounds, enums, costs, and operation-specific limits. |
| `PlaceUtilityLine`, `PlaceUtilityFacility`, `PlaceCivic`, `PlaceBusStop`, `CreateBusRoute`, `DeleteBusRoute`, `PlaceAttraction`, `PlaceRegionalGate`, `PlaceMegaProject`, `PlaceTree` | Owner or enabled guest-build permission. World gate for placements; services validate kinds, bounds, IDs, capacities, route length/stop IDs, and costs. Bus-route display names are TextService-filtered before creation. |
| `CreateDistrict` | Owner or explicit guest-build permission. District cap is enforced; supplied names are filtered and character-limited. |
| `PaintDistrict`, `SetDistrictPolicies`, `RenameDistrict`, `DeleteDistrict`, `SetActiveDistrict` | Host-only under the current allowlist. District service checks IDs, cell bounds/counts, policies, and name length. Rename text is filtered. |
| `SetTaxRates`, `SetServiceBudgets`, `SetSpecialization`, `SetAutoTrade`, `SetWeather`, `RebuildStreetFurniture` | Host-only. Tax/policy/weather services validate and clamp supported values; service budgets require a table and each supported numeric budget is clamped. `SetAutoTrade` requires a boolean. |
| `SetCityName`, `RequestManualSave`, `SetGuestBuildPermission`, `SetPlayerSettings`, `SetTutorialProgress` | Host-only. City name uses fail-closed TextService broadcast filtering; permission requires boolean; settings validate each field and clamp numeric ranges; tutorial validates integer step and booleans. Save errors are returned without replacing the last successful save. |
| `UndoConstruction`, `RedoConstruction`, `PurchaseVehicle`, `RecoverVehicle`, `ClaimGoal` | Host-only (and world gate where applicable). Services validate history availability, vehicle ownership/cost/IDs, and goal eligibility/claim state. |
| `SetSimSpeed` event | Rate-limited, finite numeric payload, host-only; simulation clamps speed to 0–3. |
| `AircraftInput` event | Rate-limited; all five values must be finite numbers; service clamps axes to −1…1 and ignores input unless the player occupies an aircraft. |
| `SetTool`, `SetUtilityOverlay` events | Rate-limited, recursively safe payload, string payload limited to 32 bytes; no server mutation. They are compatibility/client presentation state only. |
| `RequestState`, `RequestSaveStatus`, `RequestMilestones`, `QuerySelection`, `QueryCitizen`, `RequestNearestVehicle`, `RequestGarageInfo`, `GetConstructionHistory`, `RequestEventCenter` | Read-only requests; generic payload checks and rate limits apply. Query IDs/coordinates are checked by handlers/services. |
| `SetGameplayMode`, `EnterVehicle`, `ExitVehicle`, `EnterInterior`, `ExitInterior`, `DismissCityEvent` | Session gate and rate/payload checks apply. Player-local mode/vehicle/interior services validate modes, IDs, proximity/occupancy, and cleanup. Event dismissal is not a player-authored string and is owner-only under the common gate. |

Server-to-client events include economy/state/save status/notifications/milestones/environment/mode updates. They are not client-originated mutation surfaces. The current remote type map declares more server-to-client events than inbound bindings; only the handlers called out in the table accept client input.

## Residual verification

- Studio multiplayer tests and invalid-payload fuzzing: **not run**.
- Some domain checks live inside the service modules, so changing a service or remote contract requires re-reviewing both sides.
- The event type check bounds `SetTool` and `SetUtilityOverlay` strings but does not validate them against a runtime enum because the server intentionally does not consume either value.

