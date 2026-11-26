# Phase 11 — Fully playable city (modes, AI citizens, garage, aviation)

## 1. What was actually implemented

### Already present (prior pass) — retained
- Manager / Citizen / Drive / Fly mode framework
- Walkable sidewalks, VehicleSeat cars, scripted heli/plane
- Interiors (house/shop/office/apartment + lobbies)
- Mode HUD bar, placement lock outside Manager
- Architecture polish (setbacks, roofs, yards, themes)

### Added / upgraded in this pass
| System | Implementation |
|--------|----------------|
| **Citizen AI** | Destination hops: Home / Work / Shop / Transit / Recreation from real buildings + roads; mood from happiness; inspectable attributes |
| **Citizen inspect** | **C** key or QueryCitizen remote → panel with name, purpose, mood, note |
| **City Garage** | Pad ~62,60; **G** / Garage button; buy personal car ($2500 treasury); recover ($150); host-only spend |
| **Economy hook** | Purchases use `EconomyService.trySpend` — no second money system |
| **Security** | Rate limits; host-only purchase/recover; occupied-vehicle lock; disconnect cleanup |
| **UX** | First Citizen tip; wider mode bar; garage + citizen panels |

### Not claimed complete
- High-detail custom mesh buildings
- Full R15 animated NPCs for every resident
- Enterable interiors for every building
- Bus/emergency player-drive handoff from AI traffic
- Live Studio / multiplayer playtests in this session

---

## 2. Files created or modified

### Created earlier (still core)
- `src/shared/GameplayModeConfig.luau`
- `src/server/Services/GameplayModeService.luau`
- `src/server/Services/PlayableVehicleService.luau`
- `src/server/Services/InteriorService.luau`
- `src/client/Controllers/GameplayModeController.luau`

### Modified this pass
- `CitizenPresentationService.luau` — destination AI + inspect API
- `PlayableVehicleService.luau` — garage, purchase, recover
- `GameplayModeConfig.luau` — costs, garage cell, personal car cap
- `SimulationConfig.luau` — pedestrian purposes / inspect range
- `Remotes.luau` — QueryCitizen, PurchaseVehicle, RecoverVehicle, RequestGarageInfo
- `init.server.luau` — wire remotes + validation
- `GameplayModeController.luau` — garage UI, citizen panel, G/C keys
- `PHASE11.md` — this report

---

## 3. Roblox Studio setup

1. Keep **Rojo** synced (`rojo serve` is fine) or open `CitySimulator.rbxlx`.
2. Press Play (Solo).
3. Output should mention GameplayMode / PlayableVehicle / Interior / CitizenPresentation / Phase 11 ready.

**No manual RemoteEvents to create** — Remotes module creates them under `ReplicatedStorage.CityRemotes`.

**No mesh imports required.**

---

## 4. Remotes / folders / assets (auto-created at runtime)

| Name | Type |
|------|------|
| `SetGameplayMode`, `EnterVehicle`, `ExitVehicle`, `AircraftInput` | RF / RE |
| `EnterInterior`, `ExitInterior`, `RequestNearestVehicle` | RF |
| `QueryCitizen`, `PurchaseVehicle`, `RecoverVehicle`, `RequestGarageInfo` | RF |
| `GameplayModeChanged` | RE |
| `City/PlayableVehicles`, `City/AviationPads`, `City/Interiors`, `City/Pedestrians` | Folders |

---

## 5. Keyboard controls

| Context | Keys |
|---------|------|
| **Any** | **M** Manager ↔ Citizen · Mode bar buttons |
| **Manager** | Existing 1–6 tools, B/E/N/S/D/U/T/V, Settings |
| **Citizen** | WASD walk · Space jump · **F** enter vehicle/building · **C** inspect citizen · **G** garage · **V** 1st/3rd |
| **Drive** | WASD / VehicleSeat · Space brake · **F** exit · **G** garage |
| **Fly** | WASD · Space up · Shift down · I/K pitch · Q/E roll · **F** exit |

---

## 6. Tests performed

| Test | Result |
|------|--------|
| `rojo build -o CitySimulator.rbxlx` | **Passed** |
| Remotes + service wiring in source | **Verified** |
| Destination citizen AI logic | **Source-verified** |
| Garage cost uses EconomyService | **Source-verified** |
| Live Studio walk/drive/fly/garage | **Not run** (needs Studio Play) |
| Multiplayer host/guest garage | **Not run** (code: host-only spend) |
| Save load with personal cars | **Not persisted** — personal cars are session fleet (documented limitation) |

---

## 7. Known limitations

1. Personal cars are **not saved** across sessions (transient fleet; city treasury spend is saved).
2. Pedestrians are presentation Parts, not full character rigs.
3. Aircraft use scripted CFrame flight, not full VehicleSeat physics.
4. Interiors are shared rooms at Y≈400, not hollowed buildings.
5. AI traffic vehicles remain non-enterable.
6. Fuel / vehicle damage meters intentionally omitted (not simulated).

---

## 8. Studio test guide (step-by-step)

1. Play Solo → wait for city ready.
2. Place roads + residential/commercial zones near map center; wait for population.
3. Click **Citizen** (or **M**) → walk; confirm sidewalks.
4. Press **C** near pedestrians → citizen panel shows purpose/mood.
5. Open **Garage** (or **G**) → Buy personal car (host, needs $2500) or drive free city cars at ~64,60.
6. Drive with WASD → **F** exit safely.
7. Walk to helipad (~70,70) or runway (~50,80) → pilot → land → exit.
8. Approach residential/commercial building prompt → enter interior → blue exit pad.
9. **M** → Manager → confirm tools work and money reflects garage purchases.
10. Check Output for errors.

---

## Performance notes

- Ped cap still bounded (`PEDESTRIAN_MAX_ACTIVE` / visual quality).
- Personal cars capped at 2 per player; city fleet is small.
- Prefer Visual Quality Medium in Settings.
