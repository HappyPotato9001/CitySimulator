# Vehicle upgrade queue

Base: feature/vehicles-ui at 9ac3a7f. Clean at intake. Rojo output: Built project to CitySimulator.rbxlx.

## Stage 1 — source audit

- [x] Trace car and aircraft entry, controls and exit.
- [x] Trace AI lifecycle and identify the presentation boundary.
- [x] Review vehicle remote entry points.
- [x] Rank source findings and estimate visual budgets.

PlayableVehicleService uses VehicleSeat torque, speed and turn speed for cars, unanchors their assemblies at entry and attempts driver ownership. Exit releases ownership and offsets the character sideways from the vehicle. The offset is vehicle-relative even in flight. Aircraft use server Heartbeat and clamped input, with altitude limits. Helicopter bank compounds rotation each step; plane driver validity is checked separately. Runtime steering, braking, drift, flipping, noise, recovery, camera comfort and road contact remain Not run.

TrafficSimulationService uses road path cells, lane offsets, occupancy and wait/dwell states. Road deletion can repath or despawn. Incident routes, bus dwell and trade trips run in the existing systems. Visuals acquire from category pools and release independently of logical trips. Preserve the 80 active cap and existing trip, congestion and economy outputs. Existing AI kits contain 10 parts for a car, 11 for a van or emergency car and 13 for a truck or bus, based on the construction loops. At 80 vehicles the conservative live bound is 1,040 visible-model parts, excluding pooled models and playable vehicles. Low currently hides parts while retaining instances. PHASE16 describes a shared kit, but PlayableVehicleService uses its own construction code.

| Request | Baseline checks |
| --- | --- |
| SetGameplayMode | String at wrapper, supported modes in GameplayModeService, with exit on mode change |
| EnterVehicle | Nonempty string up to 64 bytes, existing model, character, proximity, driver and seat availability. No personal-owner check observed in enterVehicle |
| ExitVehicle | Caller occupancy, no target argument |
| AircraftInput | Rate and safe arguments at event, numeric inputs, clamped axes and aircraft occupancy |
| RequestNearestVehicle | Optional string, target and proximity resolution in service |
| PurchaseVehicle | Host guard, existing per-player cap and existing treasury purchase |
| RecoverVehicle | World-ready and host guards, existing target and vehicle-state checks plus existing recovery charge |
| RequestGarageInfo | Read-only garage snapshot for caller |

RemoteFunctions use the existing bindRF argument and rate boundary. No new remote is approved. Follow-up priority is safe ground exit and driver release, visual pooling and LOD, then driving feedback, handling and AI behavior. Ground exit and physics changes require Studio verification and can strand players. Defer under the brief's hard stops. Preserve garage costs, vehicle caps and persistence boundaries.

## Remaining queue

- [ ] Stage 2. Shared vehicle design, stable paint, lights, wheel animation and LOD
- [ ] Stage 3. Handling, safe recovery, surfaces, collisions, ownership, aircraft and camera
- [ ] Stage 4. Traffic spacing, priority, speeds, dispatch, bus dwell, trade and cleanup
- [ ] Stage 5. Vehicle HUD, touch, gamepad, garage and prompts
- [ ] Stage 6. Tests, counters, Studio matrix and release docs

## Merge overlap

Likely shared paths are ReleaseConfig, TEST_PLAN, and CameraController for any camera follow change. UIController, Components and Theme have pending changes in the main tree. Prefer a standalone vehicle HUD module mounted by GameplayModeController, using committed Theme and Components. The vehicle service, traffic service, road network and vehicle visual kit do not overlap the 14 pending files. No uncommitted HUD or interior dependency is assumed.
### Rojo (exit 0)
    Building project 'CitySimulator'
    Built project to CitySimulator.rbxlx
### StyLua (exit 0)

### Selene (exit 0)
    warning[unused_variable]: id is assigned a value, but never used
        ┌─ src/server/Services/TrafficSimulationService.luau:734:6
        │
    734 │     for id, v in vehicles do
        │         ^^

    Results:
    0 errors
    1 warnings
    0 parse errors
### Luau analyzer (exit 1)
    ./src/server/Services/VehicleVisualKit.luau(12,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(13,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(14,10): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(15,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(16,14): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(11,28): TypeError: Unknown type 'Vector3'
    ./src/server/Services/VehicleVisualKit.luau(19,55): TypeError: Unknown type 'Vector3'
    ./src/server/Services/VehicleVisualKit.luau(24,10): TypeError: Unknown type 'Instance'
    ./src/server/Services/VehicleVisualKit.luau(26,8): TypeError: Unknown type 'Vector3'
    ./src/server/Services/VehicleVisualKit.luau(27,9): TypeError: Unknown type 'Color3'
    ./src/server/Services/VehicleVisualKit.luau(28,12): TypeError: Unknown type 'Enum.Material'
    ./src/server/Services/VehicleVisualKit.luau(29,59): TypeError: Unknown type 'Enum.PartType'
    ./src/server/Services/VehicleVisualKit.luau(31,12): TypeError: Unknown global 'Instance'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(44,17): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(45,20): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(30,4): TypeError: Unknown type 'Part'
    ./src/server/Services/VehicleVisualKit.luau(51,51): TypeError: Unknown type 'Model'
    ./src/server/Services/VehicleVisualKit.luau(51,83): TypeError: Unknown type 'Color3'
    ./src/server/Services/VehicleVisualKit.luau(53,48): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(61,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(62,3): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(63,3): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(72,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(73,15): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(74,4): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(83,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(84,4): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(85,4): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(98,5): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(99,5): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(100,5): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(101,15): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(101,5): TypeError: Expected this to be
        '{ collide: boolean?, shape: *error-type*?, transparency: number? }?'
    but got
        '{ shape: *error-type* }'
    ./src/server/Services/VehicleVisualKit.luau(111,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(112,3): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(113,3): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(121,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(122,3): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(123,3): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(129,25): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(129,65): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(129,93): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(133,25): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(133,65): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(133,93): TypeError: Unknown global 'Enum'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(51,92): TypeError: Unknown type 'Part'
    ./src/server/Services/VehicleVisualKit.luau(143,45): TypeError: Unknown type 'Model'
    ./src/server/Services/VehicleVisualKit.luau(143,78): TypeError: Unknown type 'Color3'
    ./src/server/Services/VehicleVisualKit.luau(149,36): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(149,61): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(157,26): TypeError: Unknown global 'Color3'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(162,47): TypeError: Unknown type 'Model'
    ./src/server/Services/VehicleVisualKit.luau(175,49): TypeError: Unknown type 'Model'
    ./src/server/Services/VehicleVisualKit.luau(175,60): TypeError: Unknown type 'CFrame'
    ./src/server/Services/VehicleVisualKit.luau(190,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(190,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(190,58): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(193,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(193,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(193,58): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(198,7): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(198,18): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(198,18): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(198,45): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(198,66): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(199,7): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(201,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(201,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(201,59): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(203,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(203,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(203,59): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(206,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(206,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(209,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/VehicleVisualKit.luau(209,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(209,59): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/VehicleVisualKit.luau(209,59): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
    ./src/server/Services/TrafficSimulationService.luau(10,16): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(11,18): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(12,13): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(13,23): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(14,23): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(15,22): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(16,15): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(18,20): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(19,28): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(20,21): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(21,25): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(22,26): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(316,12): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(364,11): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(396,10): TypeError: Unknown require: unsupported path
    ./src/server/Services/TrafficSimulationService.luau(7,20): TypeError: Unknown global 'game'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(8,27): TypeError: Unknown global 'game'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(18,28): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(19,36): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(20,29): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(21,33): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(22,34): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(28,12): TypeError: Unknown type 'Types.VehicleCategory'
    ./src/server/Services/TrafficSimulationService.luau(29,11): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(33,18): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(35,9): TypeError: Unknown type 'Model'
    ./src/server/Services/TrafficSimulationService.luau(41,9): TypeError: Unknown type 'Color3'
    ./src/server/Services/TrafficSimulationService.luau(59,19): TypeError: Unknown type 'RBXScriptConnection'
    ./src/server/Services/TrafficSimulationService.luau(60,25): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(65,32): TypeError: Unknown type 'Model'
    ./src/server/Services/TrafficSimulationService.luau(73,12): TypeError: Unknown global 'Instance'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(67,34): TypeError: Unknown type 'Folder'
    ./src/server/Services/TrafficSimulationService.luau(80,7): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(81,11): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(99,17): TypeError: Unknown global 'Vector3'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(84,5): TypeError: Unknown type 'Vector3'
    ./src/server/Services/TrafficSimulationService.luau(111,15): TypeError: Unknown type 'Model'
    ./src/server/Services/TrafficSimulationService.luau(113,11): TypeError: Unknown global 'Instance'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(105,75): TypeError: Unknown type 'Model'
    ./src/server/Services/TrafficSimulationService.luau(164,13): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(164,31): TypeError: Unknown global 'CFrame'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(169,28): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(181,28): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(223,45): TypeError: Unknown type 'Types.VehicleCategory'
    ./src/server/Services/TrafficSimulationService.luau(223,68): TypeError: Unknown type 'Color3'
    ./src/server/Services/TrafficSimulationService.luau(236,10): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(316,20): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(364,19): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(396,18): TypeError: Unknown global 'script'; consider assigning to it first
    ./src/server/Services/TrafficSimulationService.luau(443,17): TypeError: Unknown type 'Types.BuildingData'
    ./src/server/Services/TrafficSimulationService.luau(444,16): TypeError: Unknown type 'Types.BuildingData'
    ./src/server/Services/TrafficSimulationService.luau(445,16): TypeError: Unknown type 'Types.BuildingData'
    ./src/server/Services/TrafficSimulationService.luau(462,32): TypeError: Unknown type 'Types.BuildingData'
    ./src/server/Services/TrafficSimulationService.luau(462,58): TypeError: Unknown type 'Types.BuildingData'
    ./src/server/Services/TrafficSimulationService.luau(486,54): TypeError: Unknown type 'Types.CityAggregates'
    ./src/server/Services/TrafficSimulationService.luau(504,7): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
    ./src/server/Services/TrafficSimulationService.luau(505,7): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
    ./src/server/Services/TrafficSimulationService.luau(503,3): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
    ./src/server/Services/TrafficSimulationService.luau(503,3): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
    ./src/server/Services/TrafficSimulationService.luau(510,30): TypeError: Unknown type 'Types.BuildingData'
    ./src/server/Services/TrafficSimulationService.luau(510,53): TypeError: Unknown type 'Types.BuildingData'
    ./src/server/Services/TrafficSimulationService.luau(581,47): TypeError: Unknown type 'Types.TrafficCityStats'
    ./src/server/Services/TrafficSimulationService.luau(624,10): TypeError: Unknown type 'Types.CellKey'
    ./src/server/Services/TrafficSimulationService.luau(626,9): TypeError: Unknown type 'Color3'
    ./src/server/Services/TrafficSimulationService.luau(711,3): TypeError: Operator '+' could not be applied to operands of types number and unknown; there is no corresponding overload for __add
### Lune (exit 0)
    Architecture: 330 catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior
    PASS missing fields mean no bond
    PASS NaN/inf/negative sanitized
    PASS total owed is principal + 10%
    PASS eligible when broke with no income
    PASS eligible at $149
    PASS refused at $150
    PASS refused with positive income
    PASS refused on NaN money
    PASS refused on NaN income
    PASS issue sets debt and count
    PASS second bond refused (lifetime cap)
    PASS refused after repaid (cap still 1)
    PASS refused while debt outstanding
    PASS repay 15% of income
    PASS repay capped by debt
    PASS repay never makes money negative
    PASS no repay when money <= 0
    PASS no repay without income
    PASS no repay when debt cleared
    PASS no repay on NaN income
    PASS repayment converges to exactly total owed
    EmergencyBondRules: 21 checks passed
    90 fixed facade mappings passed
    PASS flag OFF reproduces baseline unchanged
    PASS LOD budgets and monotonic scaling checks passed
    PASS variant functional equivalence & seed determinism passed
    PASS guide requires road, zone, home, supplied power, and supplied water
    PASS first-home boost requires an eligible lot and never boosts an existing housing stock
    PASS advice prioritizes verified needs and uses the existing refund path
    PASS placement rejection messages explain the next action
    PASS mobile default visualQuality preserves saved values and applies only to new mobile cities
    PASS Normal permits the third room
    PASS Normal rejects a fourth room
    PASS Existing room admits an eighth occupant
    PASS Normal rejects a ninth occupant
    PASS Low rejects a second room
    PASS Low permits the fourth occupant
    PASS Low rejects a fifth occupant
    PASS Known seed maps to a stable variant
    PASS Different seeds vary the layout
    PASS Valid building ID accepted
    PASS Empty and oversized IDs rejected
    PASS Numeric, NaN, infinite and table IDs rejected
    PASS Front door reach includes the exact limit
    PASS Distant and behind-door positions rejected
    PASS Non-finite positions rejected
    PASS Negative distance, -inf frontage, and NaN frontage rejected
    PASS Tower upper floor counts toward active room cap (Normal 3, Low 1)
    PASS Tower interiors flag defaults OFF
    PASS Three requests fit in the burst
    PASS Fourth request is rejected
    PASS One token refills after half a second
    PASS Reuses the vacated spawn without duplicating the third player's slot
    PASS Full spawn rows have no free spot
    PASS walking onto the exit mat returns to the street
    PASS entry spawn and next room cannot trigger the mat
    25 interior checks passed
    PASS 2x2 Commercial placement with frontage succeeds
    PASS footprint resolves to four unique cells
    PASS rotation turns the frontage edge
    PASS rotation rejects frontage on the wrong edge
    PASS overlap on any reserved cell is rejected
    PASS mixed zoning is rejected
    PASS partial footprint at map edge is rejected
    PASS tower cost uses the four existing zone-cell prices
    PASS refund uses the existing demolition rate
    PASS demolish refund never exceeds construction cost (no money exploit)
    PASS all four cardinal rotations accepted and invalid/non-finite rotations rejected
    PASS utility overlap on footprint is rejected
    PASS bus stop overlap on footprint is rejected
    PASS road overlap on footprint is rejected
    14 large-building rule checks passed
    PASS large buildings default flag is OFF
    PASS v1 ordinary save loads unchanged as v4
    PASS v2 ordinary save loads unchanged as v4
    PASS v3 ordinary save loads unchanged as v4
    PASS v4 ordinary save loads unchanged as v4
    PASS lazy bump keeps ordinary cities at v4
    PASS lazy bump writes v5 only when a large building is present
    PASS lazy bump returns to v4 after tower removal
    PASS old v4 loader rejects v5 save (fails closed)
    PASS v5 JSON round trip validates cleanly
    PASS flag OFF refuses loading tower city so tower data is preserved
    PASS v5 round trip preserves anchor, templateId, rotation, and occupancy
    PASS corrupt v5 bad templateId rejected
    PASS corrupt v5 bad rotation rejected
    PASS corrupt v5 non-Commercial tower rejected
    PASS corrupt v5 incomplete footprint zone rejected
    PASS corrupt v5 1x1 overlap on tower footprint rejected
    PASS corrupt v5 road overlap rejected
    PASS corrupt v5 bus stop overlap rejected
    PASS corrupt v5 without large building rejected
    PASS v4 save containing largeBuilding rejected
    PASS corrupt v5 non-level-5 tower rejected
    PASS nonintegral schema version rejected
    PASS createEmpty stays v4 with unset visualQuality
    PASS existing save with visualQuality=2 stays 2
    PASS existing save with visualQuality=1 stays 1
    PASS existing save with visualQuality=3 stays 3
    PASS legacy v3 save missing visualQuality stays nil (runtime defaults to 2)
    PASS save without bond keeps fields absent and stays v4
    PASS bond fields round-trip and stay v4
    PASS invalid bond fields are clamped, not rejected
    31 SaveValidator v1-v5 checks passed
    PASS delete stores verified backup then tombstones slot
    PASS tombstone includes backup checksum, deletedAt, app and schema versions
    PASS restore accepts the matching tombstone
    PASS restore refuses a live slot
    PASS repeated delete resumes without changing the tombstone
    PASS restore refuses a mismatched tombstone
    PASS restore refuses a corrupt backup
    PASS replaceTombstoneTransform atomically replaces matching tombstone
    PASS replaceTombstoneTransform cancels if slot was restored concurrently
    PASS replaceTombstoneTransform cancels on mismatched tombstone
    PASS backupKey fits within 50 chars for 16-digit UserId
    PASS deleting slot 1 requests preserving completed migration tombstone
    PASS interruption after backup leaves live city and retry completes
    PASS interruption after tombstone finishes index on retry
    PASS slot race creates a newer verified backup before retry
    PASS newer backup is never overwritten by older data
    PASS lease expiry mid-delete prevents tombstone
    17 pure deletion checks passed
    PASS legacy v1 copies and verifies
    PASS legacy v1 updates index only after copy verification
    PASS legacy v2 copies and verifies
    PASS legacy v2 updates index only after copy verification
    PASS legacy v3 copies and verifies
    PASS legacy v3 updates index only after copy verification
    PASS legacy v4 copies and verifies
    PASS legacy v4 updates index only after copy verification
    PASS corrupt legacy is preserved without slot write
    PASS migration double-run recognizes the same copy
    PASS migration never changes the legacy source
    PASS valid occupied slot is never overwritten by legacy copy
    PASS mid-migration failure resumes from stage without replacing verified slot
    PASS crash after markerless verification resumes into marker step
    PASS markerless slot checksum conflict stops without overwrite
    PASS index failure retries without replacing verified slot
    PASS crash after verified stage write safely retries
    PASS crash after marker write resumes only from staging
    PASS crash after completed index retains staging
    PASS corrupt stage fails closed during copying retry
    PASS bad initial staging read leaves slot and index untouched
    PASS failed index read prevents legacy read and all copying
    PASS migration marker survives autosave snapshot without aliasing
    PASS retry after complete ignores stage and performs no write
    PASS rejoin after complete ignores stage and performs no write
    PASS legacy changing mid-migration: staging wins and legacy is never reread
    PASS missing staging during copying retry fails closed without rereading legacy
    27 pure migration checks passed
    PASS slot city keys are distinct
    PASS slot key stays separate from legacy key
    PASS index has exactly three empty slots
    PASS empty slot allows new city
    PASS occupied slot disallows new city
    PASS copying migration slot blocks new city
    PASS empty slot may retain completed migration tombstone
    PASS valid index belongs to owner
    PASS index rejects another owner
    PASS index retains the optional completion flag
    PASS create preserves the retained staging reference
    PASS autosave preserves the retained staging reference
    PASS delete preserves the retained staging reference
    PASS restore preserves the retained staging reference
    PASS rejects retained value boolean
    PASS rejects retained value string
    PASS rejects retained value number
    PASS active lease contention never steals lock
    PASS expired lease can be replaced
    PASS wrong token cannot release lease
    PASS release writes an expired lease and permits immediate reacquisition
    PASS lease owner can renew only their lease
    PASS other session cannot renew lease
    PASS failed load blocks all writes
    PASS write cannot target an inactive slot
    PASS write can target the successfully loaded slot
    PASS soft-delete backup retention is at least 30 days
    PASS migrationStageKey fits within 50 chars for 16-digit UserId
    28 pure slot checks passed

## Stage 2 checkpoint

- [x] Add deterministic AI paint shading and refresh the cab on pool reuse. No additional Parts.
- [ ] Shared playable kits, lights, wheel changes and distance detail. Studio verification is Not run.
- Standalone analyzer failed twice with unresolved Roblox globals and Instance requires. Static type verification is BLOCKED in that environment. Rojo, StyLua, Selene (warnings recorded above) and the existing Lune suites passed for this batch.
- Stage 3 hard stop. An aircraft exit can currently place a pilot in midair. New handling, recovery, collision and flight behavior require ground-placement and lifecycle verification in Studio.
- Stage 4 hard stop for behavior changes that may alter logical trip timing, congestion or economy. Presentation paint stays independent of those calculations.
- Stage 5 hard stop for additional exit, touch driving, garage preview and aircraft telemetry controls where runtime behavior needs Studio. Any additional input channel needs separate approval. Candidate request fields would be a limited action identifier and a bounded value, with caller vehicle derived from server occupancy.
- No new vehicle-specific Lune suite or Studio counters completed.

## AI traffic lights
Existing lenses distinguish day, night and waiting. Zero new Parts. Studio appearance and performance are Not run.
### Rojo (exit 0)
~~~text
Building project 'CitySimulator'
Built project to CitySimulator.rbxlx
~~~
### Analyzer (exit 1)
~~~text
./src/server/Services/TrafficSimulationService.luau(10,16): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(11,18): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(12,13): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(13,23): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(14,23): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(15,22): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(16,15): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(18,28): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(19,20): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(20,28): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(21,21): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(22,25): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(23,26): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(401,10): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(321,12): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(369,11): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(7,20): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(8,27): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(18,36): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(19,28): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(20,36): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(21,29): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(22,33): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(23,34): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(29,12): TypeError: Unknown type 'Types.VehicleCategory'
./src/server/Services/TrafficSimulationService.luau(30,11): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(34,18): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(36,9): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(42,9): TypeError: Unknown type 'Color3'
./src/server/Services/TrafficSimulationService.luau(60,19): TypeError: Unknown type 'RBXScriptConnection'
./src/server/Services/TrafficSimulationService.luau(61,25): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(66,32): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(74,12): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(68,34): TypeError: Unknown type 'Folder'
./src/server/Services/TrafficSimulationService.luau(81,7): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(82,11): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(100,17): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(85,5): TypeError: Unknown type 'Vector3'
./src/server/Services/TrafficSimulationService.luau(112,15): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(114,11): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(106,75): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(165,13): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(165,31): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(174,28): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(186,28): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(228,45): TypeError: Unknown type 'Types.VehicleCategory'
./src/server/Services/TrafficSimulationService.luau(228,68): TypeError: Unknown type 'Color3'
./src/server/Services/TrafficSimulationService.luau(241,10): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(321,20): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(369,19): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(401,18): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(448,17): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(449,16): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(450,16): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(467,32): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(467,58): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(491,54): TypeError: Unknown type 'Types.CityAggregates'
./src/server/Services/TrafficSimulationService.luau(509,7): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(510,7): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(508,3): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(508,3): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(515,30): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(515,53): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(586,47): TypeError: Unknown type 'Types.TrafficCityStats'
./src/server/Services/TrafficSimulationService.luau(629,10): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(631,9): TypeError: Unknown type 'Color3'
./src/server/Services/TrafficSimulationService.luau(716,3): TypeError: Operator '+' could not be applied to operands of types number and unknown; there is no corresponding overload for __add
./src/server/Services/VehicleVisualKit.luau(12,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(13,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(14,10): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(15,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(16,14): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(11,28): TypeError: Unknown type 'Vector3'
./src/server/Services/VehicleVisualKit.luau(19,55): TypeError: Unknown type 'Vector3'
./src/server/Services/VehicleVisualKit.luau(24,10): TypeError: Unknown type 'Instance'
./src/server/Services/VehicleVisualKit.luau(26,8): TypeError: Unknown type 'Vector3'
./src/server/Services/VehicleVisualKit.luau(27,9): TypeError: Unknown type 'Color3'
./src/server/Services/VehicleVisualKit.luau(28,12): TypeError: Unknown type 'Enum.Material'
./src/server/Services/VehicleVisualKit.luau(29,59): TypeError: Unknown type 'Enum.PartType'
./src/server/Services/VehicleVisualKit.luau(31,12): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(44,17): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(45,20): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(30,4): TypeError: Unknown type 'Part'
./src/server/Services/VehicleVisualKit.luau(51,51): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(51,83): TypeError: Unknown type 'Color3'
./src/server/Services/VehicleVisualKit.luau(53,48): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(61,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(62,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(63,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(72,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(73,15): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(74,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(83,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(84,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(85,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(98,5): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(99,5): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(100,5): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(101,15): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(101,5): TypeError: Expected this to be
	'{ collide: boolean?, shape: *error-type*?, transparency: number? }?'
but got
	'{ shape: *error-type* }'
./src/server/Services/VehicleVisualKit.luau(111,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(112,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(113,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(121,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(122,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(123,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(129,25): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(129,65): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(129,93): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(133,25): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(133,65): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(133,93): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(51,92): TypeError: Unknown type 'Part'
./src/server/Services/VehicleVisualKit.luau(143,45): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(143,78): TypeError: Unknown type 'Color3'
./src/server/Services/VehicleVisualKit.luau(149,36): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(149,61): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(157,26): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(162,47): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(176,9): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(177,6): TypeError: Unknown type 'CFrame'
./src/server/Services/VehicleVisualKit.luau(196,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(196,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(196,58): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(199,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(199,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(199,58): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(204,7): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(204,18): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(204,18): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(204,45): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(204,66): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(205,7): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(207,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(207,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(207,59): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(209,36): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(209,60): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(213,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(213,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(213,59): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(216,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(216,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(219,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(219,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(219,59): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(219,59): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
~~~
### Selene (exit 0)
~~~text
warning[shadowing]: shadowing variable `EnvironmentService`
    ┌─ src/server/Services/TrafficSimulationService.luau:400:15
    │
 18 │ local EnvironmentService = require(script.Parent.EnvironmentService)
    │       ------------------ previously defined here
    ·
400 │     local okEnv, EnvironmentService = pcall(function()
    │                  ^^^^^^^^^^^^^^^^^^

warning[unused_variable]: id is assigned a value, but never used
    ┌─ src/server/Services/TrafficSimulationService.luau:739:6
    │
739 │     for id, v in vehicles do
    │         ^^

Results:
0 errors
2 warnings
0 parse errors
~~~
### StyLua (exit 0)
~~~text
~~~
### Lune (exit 0)
~~~text
Architecture: 330 catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior
PASS missing fields mean no bond
PASS NaN/inf/negative sanitized
PASS total owed is principal + 10%
PASS eligible when broke with no income
PASS eligible at $149
PASS refused at $150
PASS refused with positive income
PASS refused on NaN money
PASS refused on NaN income
PASS issue sets debt and count
PASS second bond refused (lifetime cap)
PASS refused after repaid (cap still 1)
PASS refused while debt outstanding
PASS repay 15% of income
PASS repay capped by debt
PASS repay never makes money negative
PASS no repay when money <= 0
PASS no repay without income
PASS no repay when debt cleared
PASS no repay on NaN income
PASS repayment converges to exactly total owed
EmergencyBondRules: 21 checks passed
90 fixed facade mappings passed
PASS flag OFF reproduces baseline unchanged
PASS LOD budgets and monotonic scaling checks passed
PASS variant functional equivalence & seed determinism passed
PASS guide requires road, zone, home, supplied power, and supplied water
PASS first-home boost requires an eligible lot and never boosts an existing housing stock
PASS advice prioritizes verified needs and uses the existing refund path
PASS placement rejection messages explain the next action
PASS mobile default visualQuality preserves saved values and applies only to new mobile cities
PASS Normal permits the third room
PASS Normal rejects a fourth room
PASS Existing room admits an eighth occupant
PASS Normal rejects a ninth occupant
PASS Low rejects a second room
PASS Low permits the fourth occupant
PASS Low rejects a fifth occupant
PASS Known seed maps to a stable variant
PASS Different seeds vary the layout
PASS Valid building ID accepted
PASS Empty and oversized IDs rejected
PASS Numeric, NaN, infinite and table IDs rejected
PASS Front door reach includes the exact limit
PASS Distant and behind-door positions rejected
PASS Non-finite positions rejected
PASS Negative distance, -inf frontage, and NaN frontage rejected
PASS Tower upper floor counts toward active room cap (Normal 3, Low 1)
PASS Tower interiors flag defaults OFF
PASS Three requests fit in the burst
PASS Fourth request is rejected
PASS One token refills after half a second
PASS Reuses the vacated spawn without duplicating the third player's slot
PASS Full spawn rows have no free spot
PASS walking onto the exit mat returns to the street
PASS entry spawn and next room cannot trigger the mat
25 interior checks passed
PASS 2x2 Commercial placement with frontage succeeds
PASS footprint resolves to four unique cells
PASS rotation turns the frontage edge
PASS rotation rejects frontage on the wrong edge
PASS overlap on any reserved cell is rejected
PASS mixed zoning is rejected
PASS partial footprint at map edge is rejected
PASS tower cost uses the four existing zone-cell prices
PASS refund uses the existing demolition rate
PASS demolish refund never exceeds construction cost (no money exploit)
PASS all four cardinal rotations accepted and invalid/non-finite rotations rejected
PASS utility overlap on footprint is rejected
PASS bus stop overlap on footprint is rejected
PASS road overlap on footprint is rejected
14 large-building rule checks passed
PASS large buildings default flag is OFF
PASS v1 ordinary save loads unchanged as v4
PASS v2 ordinary save loads unchanged as v4
PASS v3 ordinary save loads unchanged as v4
PASS v4 ordinary save loads unchanged as v4
PASS lazy bump keeps ordinary cities at v4
PASS lazy bump writes v5 only when a large building is present
PASS lazy bump returns to v4 after tower removal
PASS old v4 loader rejects v5 save (fails closed)
PASS v5 JSON round trip validates cleanly
PASS flag OFF refuses loading tower city so tower data is preserved
PASS v5 round trip preserves anchor, templateId, rotation, and occupancy
PASS corrupt v5 bad templateId rejected
PASS corrupt v5 bad rotation rejected
PASS corrupt v5 non-Commercial tower rejected
PASS corrupt v5 incomplete footprint zone rejected
PASS corrupt v5 1x1 overlap on tower footprint rejected
PASS corrupt v5 road overlap rejected
PASS corrupt v5 bus stop overlap rejected
PASS corrupt v5 without large building rejected
PASS v4 save containing largeBuilding rejected
PASS corrupt v5 non-level-5 tower rejected
PASS nonintegral schema version rejected
PASS createEmpty stays v4 with unset visualQuality
PASS existing save with visualQuality=2 stays 2
PASS existing save with visualQuality=1 stays 1
PASS existing save with visualQuality=3 stays 3
PASS legacy v3 save missing visualQuality stays nil (runtime defaults to 2)
PASS save without bond keeps fields absent and stays v4
PASS bond fields round-trip and stay v4
PASS invalid bond fields are clamped, not rejected
31 SaveValidator v1-v5 checks passed
PASS delete stores verified backup then tombstones slot
PASS tombstone includes backup checksum, deletedAt, app and schema versions
PASS restore accepts the matching tombstone
PASS restore refuses a live slot
PASS repeated delete resumes without changing the tombstone
PASS restore refuses a mismatched tombstone
PASS restore refuses a corrupt backup
PASS replaceTombstoneTransform atomically replaces matching tombstone
PASS replaceTombstoneTransform cancels if slot was restored concurrently
PASS replaceTombstoneTransform cancels on mismatched tombstone
PASS backupKey fits within 50 chars for 16-digit UserId
PASS deleting slot 1 requests preserving completed migration tombstone
PASS interruption after backup leaves live city and retry completes
PASS interruption after tombstone finishes index on retry
PASS slot race creates a newer verified backup before retry
PASS newer backup is never overwritten by older data
PASS lease expiry mid-delete prevents tombstone
17 pure deletion checks passed
PASS legacy v1 copies and verifies
PASS legacy v1 updates index only after copy verification
PASS legacy v2 copies and verifies
PASS legacy v2 updates index only after copy verification
PASS legacy v3 copies and verifies
PASS legacy v3 updates index only after copy verification
PASS legacy v4 copies and verifies
PASS legacy v4 updates index only after copy verification
PASS corrupt legacy is preserved without slot write
PASS migration double-run recognizes the same copy
PASS migration never changes the legacy source
PASS valid occupied slot is never overwritten by legacy copy
PASS mid-migration failure resumes from stage without replacing verified slot
PASS crash after markerless verification resumes into marker step
PASS markerless slot checksum conflict stops without overwrite
PASS index failure retries without replacing verified slot
PASS crash after verified stage write safely retries
PASS crash after marker write resumes only from staging
PASS crash after completed index retains staging
PASS corrupt stage fails closed during copying retry
PASS bad initial staging read leaves slot and index untouched
PASS failed index read prevents legacy read and all copying
PASS migration marker survives autosave snapshot without aliasing
PASS retry after complete ignores stage and performs no write
PASS rejoin after complete ignores stage and performs no write
PASS legacy changing mid-migration: staging wins and legacy is never reread
PASS missing staging during copying retry fails closed without rereading legacy
27 pure migration checks passed
PASS slot city keys are distinct
PASS slot key stays separate from legacy key
PASS index has exactly three empty slots
PASS empty slot allows new city
PASS occupied slot disallows new city
PASS copying migration slot blocks new city
PASS empty slot may retain completed migration tombstone
PASS valid index belongs to owner
PASS index rejects another owner
PASS index retains the optional completion flag
PASS create preserves the retained staging reference
PASS autosave preserves the retained staging reference
PASS delete preserves the retained staging reference
PASS restore preserves the retained staging reference
PASS rejects retained value boolean
PASS rejects retained value string
PASS rejects retained value number
PASS active lease contention never steals lock
PASS expired lease can be replaced
PASS wrong token cannot release lease
PASS release writes an expired lease and permits immediate reacquisition
PASS lease owner can renew only their lease
PASS other session cannot renew lease
PASS failed load blocks all writes
PASS write cannot target an inactive slot
PASS write can target the successfully loaded slot
PASS soft-delete backup retention is at least 30 days
PASS migrationStageKey fits within 50 chars for 16-digit UserId
28 pure slot checks passed
~~~

## AI wheel alignment and motion
With the vehicle visuals flag enabled, align wheel axles across the body and rotate wheels by visual distance. Pause rotation while waiting, dwelling, or on Low detail, and reset the angle on pool release. Added Parts: zero. Studio: Not run.
### Rojo (exit 0)
~~~text
Building project 'CitySimulator'
Built project to CitySimulator.rbxlx
~~~
### StyLua (exit 0)
~~~text
~~~
### Selene (exit 0)
~~~text
warning[shadowing]: shadowing variable `EnvironmentService`
    ┌─ src/server/Services/TrafficSimulationService.luau:417:15
    │
 18 │ local EnvironmentService = require(script.Parent.EnvironmentService)
    │       ------------------ previously defined here
    ·
417 │     local okEnv, EnvironmentService = pcall(function()
    │                  ^^^^^^^^^^^^^^^^^^

warning[unused_variable]: id is assigned a value, but never used
    ┌─ src/server/Services/TrafficSimulationService.luau:756:6
    │
756 │     for id, v in vehicles do
    │         ^^

Results:
0 errors
2 warnings
0 parse errors
~~~
### Analyzer (exit 1)
~~~text
./src/server/Services/TrafficSimulationService.luau(10,16): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(11,18): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(12,13): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(13,23): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(14,23): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(15,22): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(16,15): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(18,28): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(19,20): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(20,28): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(21,21): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(22,25): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(23,26): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(418,10): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(338,12): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(386,11): TypeError: Unknown require: unsupported path
./src/server/Services/TrafficSimulationService.luau(7,20): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(8,27): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(18,36): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(19,28): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(20,36): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(21,29): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(22,33): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(23,34): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(29,12): TypeError: Unknown type 'Types.VehicleCategory'
./src/server/Services/TrafficSimulationService.luau(30,11): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(34,18): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(36,9): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(42,9): TypeError: Unknown type 'Color3'
./src/server/Services/TrafficSimulationService.luau(61,19): TypeError: Unknown type 'RBXScriptConnection'
./src/server/Services/TrafficSimulationService.luau(62,25): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(67,32): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(75,12): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(69,34): TypeError: Unknown type 'Folder'
./src/server/Services/TrafficSimulationService.luau(82,7): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(83,11): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(101,17): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(86,5): TypeError: Unknown type 'Vector3'
./src/server/Services/TrafficSimulationService.luau(113,15): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(115,11): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(107,75): TypeError: Unknown type 'Model'
./src/server/Services/TrafficSimulationService.luau(167,13): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(167,31): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(191,28): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(203,28): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(245,45): TypeError: Unknown type 'Types.VehicleCategory'
./src/server/Services/TrafficSimulationService.luau(245,68): TypeError: Unknown type 'Color3'
./src/server/Services/TrafficSimulationService.luau(258,10): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(338,20): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(386,19): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(418,18): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/TrafficSimulationService.luau(465,17): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(466,16): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(467,16): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(484,32): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(484,58): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(508,54): TypeError: Unknown type 'Types.CityAggregates'
./src/server/Services/TrafficSimulationService.luau(526,7): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(527,7): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(525,3): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(525,3): TypeError: Operator '/' could not be applied to operands of types unknown and number; there is no corresponding overload for __div
./src/server/Services/TrafficSimulationService.luau(532,30): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(532,53): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/TrafficSimulationService.luau(603,47): TypeError: Unknown type 'Types.TrafficCityStats'
./src/server/Services/TrafficSimulationService.luau(646,10): TypeError: Unknown type 'Types.CellKey'
./src/server/Services/TrafficSimulationService.luau(648,9): TypeError: Unknown type 'Color3'
./src/server/Services/TrafficSimulationService.luau(733,3): TypeError: Operator '+' could not be applied to operands of types number and unknown; there is no corresponding overload for __add
./src/server/Services/VehicleVisualKit.luau(12,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(13,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(14,10): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(15,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(16,14): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(11,28): TypeError: Unknown type 'Vector3'
./src/server/Services/VehicleVisualKit.luau(19,55): TypeError: Unknown type 'Vector3'
./src/server/Services/VehicleVisualKit.luau(24,10): TypeError: Unknown type 'Instance'
./src/server/Services/VehicleVisualKit.luau(26,8): TypeError: Unknown type 'Vector3'
./src/server/Services/VehicleVisualKit.luau(27,9): TypeError: Unknown type 'Color3'
./src/server/Services/VehicleVisualKit.luau(28,12): TypeError: Unknown type 'Enum.Material'
./src/server/Services/VehicleVisualKit.luau(29,59): TypeError: Unknown type 'Enum.PartType'
./src/server/Services/VehicleVisualKit.luau(31,12): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(44,17): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(45,20): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(30,4): TypeError: Unknown type 'Part'
./src/server/Services/VehicleVisualKit.luau(51,51): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(51,83): TypeError: Unknown type 'Color3'
./src/server/Services/VehicleVisualKit.luau(53,48): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(61,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(62,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(63,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(72,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(73,15): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(74,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(83,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(84,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(85,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(98,5): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(99,5): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(100,5): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(101,15): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(101,5): TypeError: Expected this to be
	'{ collide: boolean?, shape: *error-type*?, transparency: number? }?'
but got
	'{ shape: *error-type* }'
./src/server/Services/VehicleVisualKit.luau(111,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(112,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(113,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(121,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(122,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(123,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(129,25): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(129,65): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(129,93): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(133,25): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(133,65): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(133,93): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(51,92): TypeError: Unknown type 'Part'
./src/server/Services/VehicleVisualKit.luau(143,45): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(143,78): TypeError: Unknown type 'Color3'
./src/server/Services/VehicleVisualKit.luau(149,36): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(149,61): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(157,26): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(162,47): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(176,9): TypeError: Unknown type 'Model'
./src/server/Services/VehicleVisualKit.luau(177,6): TypeError: Unknown type 'CFrame'
./src/server/Services/VehicleVisualKit.luau(197,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(197,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(197,58): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(200,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(200,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(200,58): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(205,7): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(205,18): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(205,18): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(205,45): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(205,66): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(206,34): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(206,71): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(208,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(208,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(208,59): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(210,36): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(210,60): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(214,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(214,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(214,59): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(217,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(217,38): TypeError: Type function instance mul<T, number> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(220,24): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/VehicleVisualKit.luau(220,38): TypeError: Type function instance unm<T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(220,59): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/VehicleVisualKit.luau(220,59): TypeError: Type function instance mul<number, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
~~~
### Lune (exit 0)
~~~text
Architecture: 330 catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior
PASS missing fields mean no bond
PASS NaN/inf/negative sanitized
PASS total owed is principal + 10%
PASS eligible when broke with no income
PASS eligible at $149
PASS refused at $150
PASS refused with positive income
PASS refused on NaN money
PASS refused on NaN income
PASS issue sets debt and count
PASS second bond refused (lifetime cap)
PASS refused after repaid (cap still 1)
PASS refused while debt outstanding
PASS repay 15% of income
PASS repay capped by debt
PASS repay never makes money negative
PASS no repay when money <= 0
PASS no repay without income
PASS no repay when debt cleared
PASS no repay on NaN income
PASS repayment converges to exactly total owed
EmergencyBondRules: 21 checks passed
90 fixed facade mappings passed
PASS flag OFF reproduces baseline unchanged
PASS LOD budgets and monotonic scaling checks passed
PASS variant functional equivalence & seed determinism passed
PASS guide requires road, zone, home, supplied power, and supplied water
PASS first-home boost requires an eligible lot and never boosts an existing housing stock
PASS advice prioritizes verified needs and uses the existing refund path
PASS placement rejection messages explain the next action
PASS mobile default visualQuality preserves saved values and applies only to new mobile cities
PASS Normal permits the third room
PASS Normal rejects a fourth room
PASS Existing room admits an eighth occupant
PASS Normal rejects a ninth occupant
PASS Low rejects a second room
PASS Low permits the fourth occupant
PASS Low rejects a fifth occupant
PASS Known seed maps to a stable variant
PASS Different seeds vary the layout
PASS Valid building ID accepted
PASS Empty and oversized IDs rejected
PASS Numeric, NaN, infinite and table IDs rejected
PASS Front door reach includes the exact limit
PASS Distant and behind-door positions rejected
PASS Non-finite positions rejected
PASS Negative distance, -inf frontage, and NaN frontage rejected
PASS Tower upper floor counts toward active room cap (Normal 3, Low 1)
PASS Tower interiors flag defaults OFF
PASS Three requests fit in the burst
PASS Fourth request is rejected
PASS One token refills after half a second
PASS Reuses the vacated spawn without duplicating the third player's slot
PASS Full spawn rows have no free spot
PASS walking onto the exit mat returns to the street
PASS entry spawn and next room cannot trigger the mat
25 interior checks passed
PASS 2x2 Commercial placement with frontage succeeds
PASS footprint resolves to four unique cells
PASS rotation turns the frontage edge
PASS rotation rejects frontage on the wrong edge
PASS overlap on any reserved cell is rejected
PASS mixed zoning is rejected
PASS partial footprint at map edge is rejected
PASS tower cost uses the four existing zone-cell prices
PASS refund uses the existing demolition rate
PASS demolish refund never exceeds construction cost (no money exploit)
PASS all four cardinal rotations accepted and invalid/non-finite rotations rejected
PASS utility overlap on footprint is rejected
PASS bus stop overlap on footprint is rejected
PASS road overlap on footprint is rejected
14 large-building rule checks passed
PASS large buildings default flag is OFF
PASS v1 ordinary save loads unchanged as v4
PASS v2 ordinary save loads unchanged as v4
PASS v3 ordinary save loads unchanged as v4
PASS v4 ordinary save loads unchanged as v4
PASS lazy bump keeps ordinary cities at v4
PASS lazy bump writes v5 only when a large building is present
PASS lazy bump returns to v4 after tower removal
PASS old v4 loader rejects v5 save (fails closed)
PASS v5 JSON round trip validates cleanly
PASS flag OFF refuses loading tower city so tower data is preserved
PASS v5 round trip preserves anchor, templateId, rotation, and occupancy
PASS corrupt v5 bad templateId rejected
PASS corrupt v5 bad rotation rejected
PASS corrupt v5 non-Commercial tower rejected
PASS corrupt v5 incomplete footprint zone rejected
PASS corrupt v5 1x1 overlap on tower footprint rejected
PASS corrupt v5 road overlap rejected
PASS corrupt v5 bus stop overlap rejected
PASS corrupt v5 without large building rejected
PASS v4 save containing largeBuilding rejected
PASS corrupt v5 non-level-5 tower rejected
PASS nonintegral schema version rejected
PASS createEmpty stays v4 with unset visualQuality
PASS existing save with visualQuality=2 stays 2
PASS existing save with visualQuality=1 stays 1
PASS existing save with visualQuality=3 stays 3
PASS legacy v3 save missing visualQuality stays nil (runtime defaults to 2)
PASS save without bond keeps fields absent and stays v4
PASS bond fields round-trip and stay v4
PASS invalid bond fields are clamped, not rejected
31 SaveValidator v1-v5 checks passed
PASS delete stores verified backup then tombstones slot
PASS tombstone includes backup checksum, deletedAt, app and schema versions
PASS restore accepts the matching tombstone
PASS restore refuses a live slot
PASS repeated delete resumes without changing the tombstone
PASS restore refuses a mismatched tombstone
PASS restore refuses a corrupt backup
PASS replaceTombstoneTransform atomically replaces matching tombstone
PASS replaceTombstoneTransform cancels if slot was restored concurrently
PASS replaceTombstoneTransform cancels on mismatched tombstone
PASS backupKey fits within 50 chars for 16-digit UserId
PASS deleting slot 1 requests preserving completed migration tombstone
PASS interruption after backup leaves live city and retry completes
PASS interruption after tombstone finishes index on retry
PASS slot race creates a newer verified backup before retry
PASS newer backup is never overwritten by older data
PASS lease expiry mid-delete prevents tombstone
17 pure deletion checks passed
PASS legacy v1 copies and verifies
PASS legacy v1 updates index only after copy verification
PASS legacy v2 copies and verifies
PASS legacy v2 updates index only after copy verification
PASS legacy v3 copies and verifies
PASS legacy v3 updates index only after copy verification
PASS legacy v4 copies and verifies
PASS legacy v4 updates index only after copy verification
PASS corrupt legacy is preserved without slot write
PASS migration double-run recognizes the same copy
PASS migration never changes the legacy source
PASS valid occupied slot is never overwritten by legacy copy
PASS mid-migration failure resumes from stage without replacing verified slot
PASS crash after markerless verification resumes into marker step
PASS markerless slot checksum conflict stops without overwrite
PASS index failure retries without replacing verified slot
PASS crash after verified stage write safely retries
PASS crash after marker write resumes only from staging
PASS crash after completed index retains staging
PASS corrupt stage fails closed during copying retry
PASS bad initial staging read leaves slot and index untouched
PASS failed index read prevents legacy read and all copying
PASS migration marker survives autosave snapshot without aliasing
PASS retry after complete ignores stage and performs no write
PASS rejoin after complete ignores stage and performs no write
PASS legacy changing mid-migration: staging wins and legacy is never reread
PASS missing staging during copying retry fails closed without rereading legacy
27 pure migration checks passed
PASS slot city keys are distinct
PASS slot key stays separate from legacy key
PASS index has exactly three empty slots
PASS empty slot allows new city
PASS occupied slot disallows new city
PASS copying migration slot blocks new city
PASS empty slot may retain completed migration tombstone
PASS valid index belongs to owner
PASS index rejects another owner
PASS index retains the optional completion flag
PASS create preserves the retained staging reference
PASS autosave preserves the retained staging reference
PASS delete preserves the retained staging reference
PASS restore preserves the retained staging reference
PASS rejects retained value boolean
PASS rejects retained value string
PASS rejects retained value number
PASS active lease contention never steals lock
PASS expired lease can be replaced
PASS wrong token cannot release lease
PASS release writes an expired lease and permits immediate reacquisition
PASS lease owner can renew only their lease
PASS other session cannot renew lease
PASS failed load blocks all writes
PASS write cannot target an inactive slot
PASS write can target the successfully loaded slot
PASS soft-delete backup retention is at least 30 days
PASS migrationStageKey fits within 50 chars for 16-digit UserId
28 pure slot checks passed
~~~
