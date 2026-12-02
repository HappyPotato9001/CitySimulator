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
