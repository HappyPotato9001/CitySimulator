# Phase 12 — Living simulation: traffic intelligence, routines, analytics

## Audit verdict

Phases 1–11 already provided road graphs, A* routing, congestion metrics, demand, land value, transit, services, day/night, and history samples. Phase 12 **wires and deepens** those systems rather than replacing them.

---

## 1. Completed functionality

| System | What changed |
|--------|----------------|
| **Traffic** | Congestion overlay now uses server `RoadNetworkService.getOverlayData()` via snapshot; vehicles **repath once** if a road segment is deleted mid-trip |
| **Citizens** | Day-phase weighted destinations (morning work, midday shop, evening home/recreation, night home) using `EnvironmentService.getDayPhase()` |
| **Demand** | Multi-factor breakdown (`demandFactors`) shown under demand bars + City Overview |
| **Business ops** | Compact `businessOps` block on city snapshot (employment, job fill, congestion, net, transit, incidents) |
| **Analytics** | **Charts** top-bar panel — bar charts from real `history` (Pop / Happy / Congestion / Money) |
| **Districts** | Policy toggles: Energy Save, Recycle, Transit Boost, Tax ±adj (real `SetDistrictPolicies`) |
| **History** | Samples now include `congestion` |

### Preserved (not rewritten)

Placement, economy money balance, utilities, transit routes, incidents, save schema **v4**, Phase 11 modes/vehicles/interiors.

---

## 2. Files created / modified

### Created
- `PHASE12.md`

### Modified
- `src/shared/Types.luau` — DemandFactor*, CongestionOverlayCell, BusinessOpsSnapshot, snapshot fields, history.congestion
- `src/shared/SimulationConfig.luau` — `PED_ROUTINE` day-phase weights
- `src/server/Services/DemandService.luau` — factor lists + `getFactors()`
- `src/server/Services/SimulationService.luau` — overlay, demandFactors, businessOps, history congestion
- `src/server/Services/TrafficSimulationService.luau` — mid-route repath
- `src/server/Services/CitizenPresentationService.luau` — routine-weighted destinations
- `src/client/Controllers/UIController.luau` — server congestion overlay, factor copy, Charts panel, district policies
- `README.md`

---

## 3. Manual Studio setup

None beyond Rojo sync / Play. No new remotes (reuses `CityStateUpdated`, `SetDistrictPolicies`).

---

## 4. Remotes / assets

| Item | Notes |
|------|--------|
| New Remotes | **None** |
| New models | **None** |
| Folders | Existing `City/*` |

---

## 5. Tests

| Test | Result |
|------|--------|
| `rojo build -o CitySimulator.rbxlx` | **Passed** |
| Snapshot fields wired in source | **Verified** |
| Live Studio congestion overlay / charts / routines | **Not run** (needs Play Solo) |
| Save load with new optional snapshot fields | **Compatible** (client ignores missing; not persisted beyond normal city data) |

---

## 6. Limitations

1. Citizen routines affect **presentation NPCs only** — authoritative population remains building occupancy.
2. Charts are Frame bars, not a charting library.
3. District tax adj applies equal R/C/I for simplicity (still real policy fields).
4. Full CS2-grade supply-chain visualization not expanded beyond existing Phase 9 Economy panel.
5. No schema bump — history/agents remain transient.

---

## 7. Studio test guide

1. Play Solo → zone R/C/I + roads → wait for population & traffic.
2. **V** → Traffic overlay → green/yellow/red plates from **server congestion** (not only nearby models).
3. Watch demand bar tooltips for factor fragments (e.g. `Housing pressure+12`).
4. Open **City** (N) → Ops summary + demand reasons.
5. Open **Charts** → cycle Pop / Happy / Cong / $ after several ticks.
6. **D** → create district → paint → toggle Energy/Recycle/Transit/Tax → confirm toast.
7. Bulldoze a road under traffic → vehicles should repath or despawn (no hang).
8. Day/night → citizen inspect (**Citizen** mode + **C**) purposes should bias with time of day.

---

## 8. How systems connect

```
EnvironmentService.dayPhase
        ↓
CitizenPresentation (visual routines)
        ↓
RoadNetwork congestion ──→ snapshot.congestionOverlay ──→ Traffic overlay UI
        ↓
TrafficSimulation (trips + repath)
        ↓
DemandService (compute + factors) ──→ demand bars / City panel
        ↓
EconomyService budget + aggregates ──→ businessOps
        ↓
history samples ──→ Charts panel
District policies ──→ tax/utility/transit/waste (existing server effects)
```

All money still flows through the single `EconomyService` balance and existing save blob.
