# Phase 14 — Living Metropolis, Events, Regional Links & Advanced Simulation

## Summary

Phase 14 consolidates dynamic city alerts into an **Event Center**, adds **optional goals** with one-shot rewards, wires **weather → tourism/happiness**, expands **condition-driven city events** (services, dispatch failures, regional links), and exposes **happiness factor breakdowns** and **city development stages** from live simulation data.

No second economy, traffic, or save architecture was introduced.

### Implemented

| System | What shipped |
|--------|----------------|
| **Event Center** | Unified inbox: city events + live incidents + disasters + weather. Focus camera, dismiss city events. Top bar **Alerts** / **J**. |
| **Dynamic events** | Extended `CityEventService`: service capacity, waste backlog, education gaps, no-trade, storm, undispatched emergencies. Cooldowns + max active preserved. |
| **Emergency response** | Existing IncidentService dispatch surfaced in Event Center with real status (responding / no route). |
| **Weather effects** | Config `tourismMult` / `happinessDelta` per weather; tourism arrivals and happiness use them; road speeds already used `roadSpeedMult`. |
| **Regional** | Trade-capacity alert when population ≥ 60 and no gate; trade stats remain on economy/traffic panels. |
| **Satisfaction** | Happiness factors (employment, housing, taxes, weather, cleanliness, crime, …) on snapshot + Event Center. |
| **Goals** | 7 optional goals (`GoalConfig`); claim once (host); persisted in `progression.claimedGoals`. |
| **City stages** | Settlement → Town → City → Metropolis → Regional Center from pop/happiness/roads. |
| **History** | Existing bounded sim history + Event Center resolved-event archive (session, not saved). |

### Incomplete / limited

- Events / incidents / sim history remain **transient** (not in DataStore) by design.
- No full scenario campaign with time limits.
- Weather forecast UI not added (would be fabricated without a real forecast model).
- Dispatch reassignment when roads change mid-response not rewritten (existing spawn path kept).
- Live Studio playtests not run this session; `rojo build` passed.

---

## Files created

- `src/shared/GoalConfig.luau`
- `src/server/Services/GoalService.luau`
- `PHASE14.md`

## Files modified

- `CityEventService.luau` — event center payload, history, new triggers, `pushExternal`
- `EnvironmentService.luau` — tourism/happiness getters, active effects
- `VisualConfig.luau` — weather tourismMult / happinessDelta
- `TourismService.luau` — weatherMult
- `HappinessService.luau` — weather/cleanliness/crime + `getFactors`
- `SimulationService.luau` — wire weather, goals, event center on snapshot
- `ProgressionService.luau` — enable GoalService on city ready
- `SaveDataService.luau` / `SaveValidator.luau` / `Types.luau` — claimedGoals
- `Remotes.luau` / `init.server.luau` — DismissCityEvent, ClaimGoal, RequestEventCenter
- `UIController.luau` — Event Center UI, Alerts badge, **J** hotkey
- `README.md`

---

## Studio setup

1. Rojo sync / rebuild as usual (remotes created at runtime).
2. No new Workspace assets required.
3. Play as city host (Manager) for dismiss/claim.

---

## Controls

| Action | How |
|--------|-----|
| Open Event Center | Top **Alerts** or **J** |
| Focus incident/event | **Focus** on a row with coordinates |
| Dismiss alert | **Dismiss** (city events only) |
| Claim goal reward | **Claim** when goal shows ★ Ready |
| Weather override | Settings (existing) |
| Regional gate | Tourism toolbar → Regional Gate |

---

## Save compatibility

- Schema remains **v4**.
- Optional `progression.claimedGoals` — older saves load with empty claims.
- Active events/incidents not persisted (same as Phases 6–7).

---

## Tests

| Test | Result |
|------|--------|
| `rojo build` | **Passed** |
| Studio playtests (events, claim, weather) | **Not executed** |

### Manual checklist

1. Load existing city — construction/money intact.
2. Run sim until a congestion/utility/service alert appears → Event Center lists it.
3. Start a fire (or wait) → incident row shows dispatch status; Focus pans camera.
4. Set Storm weather → tourism/road effects and weather alert.
5. Complete “Open for Trade” → Claim once → reconnect does not re-pay.
6. City Overview shows city stage; happiness factors listed in Event Center.
7. Older save without `claimedGoals` loads cleanly.

---

## Integration

Events evaluate after each sim tick from the same `CityStateSnapshot` used by the HUD. Weather multipliers apply inside `TourismService` / `HappinessService` before budget and demand. Goals and milestones share SaveDataService one-shot unlock patterns. Regional trade continues through `TradeService` gates; Phase 14 only surfaces capacity gaps as actionable alerts.
