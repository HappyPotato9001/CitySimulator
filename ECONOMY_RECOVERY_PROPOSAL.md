# Economy Recovery Proposal — Broke-With-No-Income Deadlock

**Status:** **Option A implemented** (owner-approved). Pure rules in `src/shared/EmergencyBondRules.luau`; server hook in `EconomyService.issueEmergencyBond` / `applySimulationTick`; owner-only `TakeEmergencyBond` RemoteFunction (no client arguments, `worldGate`, default rate bucket); **Emergency bond** button in the Budget panel. Additive optional `economy.bondRemaining` / `economy.bondsTaken` fields are written only after a bond is taken (no schema bump; ordinary saves unchanged). Lune: `EmergencyBondRules.test.luau` 21 checks, `SaveValidator.test.luau` +3 bond checks. Studio check `ECO-1` → **Not run**. Options B and C below are not implemented.  
**Rollback note:** a pre-bond server build ignores the bond fields, so the outstanding debt would be dropped (city keeps the cash). No data loss otherwise.  
**Problem:** A player who spends down `Config.STARTING_MONEY` (`$100,000`) to below the cheapest income-enabling build (`Config.ZONE_COST_PER_CELL = $50`, Local road `$60`) while having `totalIncome == 0`, zero Undo history, and zero refundable structures cannot earn tax revenue and is soft-locked unless they delete the city slot. Today, the client `"Next move"` advisor (`UIController.luau`) points only to existing **Undo** and **Bulldoze** refunds (`25%` road, `20%` conduit, `10%` building, `0%` empty zone).

Below are three server-authoritative recovery options for owner decision. None adds client-side money controls; all preserve the single `EconomyService` balance.

---

## Option A — One-Time Emergency Municipal Bond / Starter Loan

- **Concept:** Allow the city host to take one capped municipal bond (e.g., `$5,000` principal) repaid automatically via a fixed deduction per positive-net tick (e.g., `15%` of gross tax income until `$5,500` total is repaid).
- **Hook into `EconomyService`:**
  - New server-only function `EconomyService.issueEmergencyBond(player)` calling `EconomyService.addMoney(principal, "emergency_bond")` and setting `bondRemaining = principal + fee`.
  - Repayment deducted inside `EconomyService.applySimulationTick(...)` before final `net` calculation, clamped so repayment never drives `money < 0`.
  - Requires an additive optional `economy.bondRemaining` field (and optional `progression.emergencyBondCount`) in `SaveValidator.luau` / `SaveDataService.luau`, plus a new owner-only RemoteFunction (or reuse of an explicit policy action after approval).
- **Server validation & frequency:**
  - Owner-only (`SaveDataService.isOwner(player)`), world ready, `money < Config.ROAD_COST_PER_CELL + Config.ZONE_COST_PER_CELL` (`$150`), `lastBudget.totalIncome <= 0`, `bondRemaining == 0`, and `emergencyBondCount < 1` (lifetime once per city slot, or cooldown >= 120 simulated days).
- **Exploit risk:** **Medium.** Players could intentionally drain cash to `$0` on durable assets (facilities/roads) to claim `$5,000` free liquidity if the bond were interest-free or repeatable. Requiring `totalIncome <= 0`, a small repayment fee (`+10%`), and a strict lifetime cap (`1` per city, persisted in slot data) prevents infinite money loops.
- **Economic effect:** Eliminates the zero-asset soft-lock completely without creating free net wealth (net `-10%` over time once taxes resume).

---

## Option B — Temporary Upkeep Freeze + Zero-Cost Starter Lot Recovery (Grace Mode)

- **Concept:** When a city is strictly broke (`money < $100`) and has `totalIncome <= 0` and `population == 0`, pause recurring road/utility/building maintenance (`expenses = 0`) and raise `Bulldoze` refunds for recently placed unused roads/utilities from `25%` to `75%` (still strictly `< 100%` so build-and-demolish can never profit!).
- **Hook into `EconomyService` & `BulldozeService`:**
  - Inside `EconomyService.applySimulationTick(...)`: if `money < 100 and grossIncome <= 0 and agg.population == 0`, scale recurring maintenance expenses to `0` (`expenses = 0`, `net = 0`) so maintenance cannot drain the player further while recovering.
  - Inside `BulldozeService.bulldoze` (or `RoadService`/`UtilityService` refund calculation): when `EconomyService.getMoney() < 150 and EconomyService.getLastBudget().totalIncome <= 0`, refund `math.floor(buildCost * 0.75)` via existing `EconomyService.refund(...)` instead of `0.25`.
- **Server validation & frequency:**
  - Purely reactive server-side state check inside `applySimulationTick` and `Bulldoze`; **no new RemoteFunction**, **no new persisted save field**, **no schema bump**.
  - Fires automatically whenever `money < $150` and `totalIncome <= 0` and stops immediately once treasury `>= $150` or tax income `> 0`.
- **Exploit risk:** **Very Low.** Because `75% < 100%`, repeatedly building and bulldozing always loses `25%` per cycle and can never create net money. Pausing maintenance only applies at `population == 0` and `totalIncome <= 0`, so established cities cannot abuse it to dodge upkeep.
- **Economic effect:** Zero inflation; recovers almost every accidental overspend where the player still owns at least one road/conduit/facility. **Limitation:** Does *not* rescue a player who somehow reached `$0` with zero structures on the entire map (`roads == 0`, `facilities == 0`, `buildings == 0`).

---

## Option C — One-Time Civic Starter Grant on Truly Empty Broke City (Strict Anti-Softlock Floor)

- **Concept:** If a player reaches the literal impossible state—`money < $150`, `totalIncome <= 0`, `population == 0`, AND `refundableAssetValue == 0` (zero roads, zero facilities, zero buildings, empty Undo stack)—grant a one-time small civic restart stipend (`$1,000`, enough for ~10 Local roads + 8 residential zones) via an explicit host button (`Claim Emergency Grant` in the `"Next move"` panel).
- **Hook into `EconomyService`:**
  - Server-only `EconomyService.claimStarterStipend(player)` calling `EconomyService.addMoney(1_000, "starter_stipend")`.
  - Persists an additive optional boolean `progression.starterStipendClaimed = true` (no schema bump required; missing defaults `false`), plus requires a dedicated owner-only RemoteFunction (or explicit approval).
- **Server validation & frequency:**
  - Owner-only, `worldReady`, `money < 150`, `population == 0`, `RoadService.getRoadCount() == 0`, `BuildingService.getBuildingCount() == 0`, `UtilityService.getFacilityCount() == 0`, `ConstructionHistoryService.canUndo() == false`, and `starterStipendClaimed == false`.
  - Maximum frequency: **strictly once per city slot lifetime**.
- **Exploit risk:** **Negligible.** Clearing the entire city down to zero roads/buildings/facilities and `< $150` cash destroys `$100,000` of starting capital to receive `$1,000` once—strictly value-destroying and impossible to loop.
- **Economic effect:** Guarantees zero soft-lock even in the empty-map edge case while adding at most `$1,000` (`1%` of starting funds) once per city.

---

## Recommendation Summary

| Option | Solves Empty-Map Deadlock? | New Remote? | Save Field Needed? | Exploit Risk |
|---|---|---|---|---|
| **A — Emergency Bond (`$5k` + `10%` fee)** | Yes | Yes | Optional `bondRemaining` | Medium (mitigated by 1x cap + fee) |
| **B — Upkeep Pause + `75%` Emergency Bulldoze** | Partial (needs >= 1 asset) | **No** | **No** | Very Low |
| **C — Once-Ever Empty-Map `$1k` Stipend** | Yes | Yes | Optional `starterStipendClaimed` | Negligible |

**Suggested combination (awaiting owner approval):** Ship **Option B** first (zero new remotes, zero save changes, fixes 99% of overspend mistakes safely) and optionally pair with **Option C** if empty-map deadlock recovery is required for launch.
