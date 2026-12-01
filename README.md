# City Simulator project (`0.2.0` RC)

Current source and release status are documented in **[QUALITY_SCORECARD.md](QUALITY_SCORECARD.md)**, **[PUBLISHING.md](PUBLISHING.md)**, **[TEST_PLAN.md](TEST_PLAN.md)**, and **[PHASE18.md](PHASE18.md)**. Historical implementation notes remain in `PHASE10.md`–`PHASE17.md` and may describe older behavior; current code and the latest RC docs are authoritative.

Developer guidance: [CONTRIBUTING.md](CONTRIBUTING.md), [AGENTS.md](AGENTS.md), [architecture](ARCHITECTURE.md), [UI style guide](UI_STYLE_GUIDE.md), [building variants](BUILDING_VARIANTS.md), and [remote security audit](REMOTE_AUDIT.md). Release blockers, the [scorecard](QUALITY_SCORECARD.md), [Studio test plan](TEST_PLAN.md), [publishing checklist](PUBLISHING.md), [listing & release test matrix](release/LISTING.md), [slot migration plan](SLOT_MIGRATION_PLAN.md), [save-size plan](SAVE_SIZE_PLAN.md), [economy recovery proposal](ECONOMY_RECOVERY_PROPOSAL.md), and [tool lookup](TOOLING_LOOKUP.md) are documented separately.

## Complete phase summary (Phases 1–18 & `0.2.0` RC)

| Phase | Summary | Doc |
|---|---|---|
| **1–5** | Map, roads, zoning, buildings, money, camera, HUD, population/jobs/demand/taxes, power/water/sewage utilities, traffic & buses, DataStore persistence, session locks, milestones, tutorial, settings | Below |
| **6** | Central sim scheduler, gradual occupancy & utility grace hysteresis, workforce model, city events, pooled pedestrians | Below |
| **7** | Public services (fire/police/health/education/waste), emergency dispatch, districts & policies, service budgets, optional disasters | Below |
| **8** | Multi-tier roads & bridges/elevation, terrain height sculpting, traffic lights & stop signs | `src/shared/RoadCatalog.luau` |
| **9** | Economic specializations, supply chain resource stocks, import/export trade gates, tourism attractions | `src/shared/EconomyConfig.luau` |
| **10** | Procedural seeded buildings & district themes, street furniture, day/night & weather, vehicle/pedestrian visual polish | [PHASE10.md](PHASE10.md) |
| **11** | Playable Manager / Citizen / Drive / Fly modes, personal/city vehicles, aircraft, citizen inspector | [PHASE11.md](PHASE11.md) |
| **12** | Congestion overlay, demand factor breakdowns, day-phase routines, business ops snapshot, analytics charts, district policy UI | [PHASE12.md](PHASE12.md) |
| **13** | Session undo/redo (`Ctrl+Z`/`Ctrl+Y`), staged mega-projects (`G`), decorative tree landscaping, pollution view | [PHASE13.md](PHASE13.md) |
| **14** | Event Center (`J`), condition-driven events, one-shot optional goals, city stages, happiness breakdown | [PHASE14.md](PHASE14.md) |
| **15** | Responsive safe-area HUD, unified `Theme` & `Components`, modernized `ConstructionDock`, touch/accessibility foundations | [PHASE15.md](PHASE15.md) |
| **16** | Road geometry/markings polish, destination-aware pedestrians, visual refinement | [PHASE16.md](PHASE16.md) |
| **17** | Stability, remote validation & rate-limit audit, fail-closed `TextService` filtering, host-leave flow, verified tutorial | [PHASE17.md](PHASE17.md) |
| **18** | 3-slot save menu (`CitySimulator_SlotIndex_v1`), retry-safe legacy `u_<UserId>` migration, soft delete with >=30-day backups, 2×2 office tower pilot with lazy **v5** saves (`ENABLE_LARGE_BUILDINGS = false`), bounded single-cell enterable interiors (`ENABLE_TOWER_INTERIORS = false`), first-10-minutes guide/onboarding | [PHASE18.md](PHASE18.md), [FIRST_CITY.md](FIRST_CITY.md) |
| **`0.2.0` RC** | Touch targets `>= 44×44`, two-finger pan, colorblind overlays, vehicle pooling/LODs, `StudioPerfHarness`, default-OFF `FacadeStyle`/`HUD_LAYOUT`/`ReleaseAnalytics`, mobile first-run Low quality default, centralized `worldGate` & 10s manual-save cooldown, save/economy `Log.debug`, `ECONOMY_RECOVERY_PROPOSAL.md`, verified Rojo/StyLua/Selene/Lune gates | [RELEASE_NOTES.md](RELEASE_NOTES.md), [QUALITY_SCORECARD.md](QUALITY_SCORECARD.md) |

---

## Phase 14 — Living metropolis & event center

See **[PHASE14.md](PHASE14.md)** — Event Center (**J** / Alerts), condition-driven events, optional goals (one-shot claims), weather→tourism/happiness, city stages, happiness factor breakdown. Schema v4 + `claimedGoals`.

---

## Phase 13 — Construction, mega-projects & world building

See **[PHASE13.md](PHASE13.md)** — session undo/redo (Ctrl+Z/Y), staged mega-projects (**G**), PlantTree landscaping, pollution view, terrain history, elevated roads as bridges. Schema v4 additive fields (`megaProjects`, `landscaping`).

---

## Phase 12 — Living simulation & analytics

See **[PHASE12.md](PHASE12.md)** — server congestion overlay, demand factor breakdowns, day-phase citizen routines, business ops snapshot, Charts panel, district policy toggles.

---

## Phase 11 — Manager / Citizen / Drive / Fly

See **[PHASE11.md](PHASE11.md)** for the full playable-city loop.

| Mode | How |
|------|-----|
| **Manager** | Default god-cam city builder |
| **Citizen** | **M** — walk · **C** inspect people · **G** garage |
| **Drive** | City cars ~64,60 or buy at garage ~62,60 |
| **Fly** | Helipad ~70,70 / runway ~50,80 |

---

## Phase 10 — Visuals, weather & immersion

See **[PHASE10.md](PHASE10.md)** for full deliverables, Studio setup, test checklist, and known limits.

| Feature | Status |
|---------|--------|
| Procedural buildings + district ArchThemes | Working — seeded, road-facing, level-aware |
| Street furniture | Working — sparse lights/trees/benches/sidewalks |
| Day/night + weather | Working — server authority, client Lighting/rain |
| Pedestrian / vehicle polish | Working — pooled peds; vehicle wheels/lights |
| Visual settings | Working — quality, camera, weather override (host save) |
| Save schema | **v4** (+ optional `environment` / settings fields) |

**Hotkeys (unchanged + Settings):** 1–5 tools · **S** services · **D** districts (+ Theme) · **U** utilities · **T** transit · **V** views · Settings for weather/quality.

---

## Phase 7 — Public services, emergencies, districts

| Feature | Status |
|---------|--------|
| Fire / police / medical incidents | Working — spawn, dispatch on roads, resolve, damage |
| Civic buildings (fire, police, clinic, hospital, schools, waste) | Placeable (**S** toolbar), coverage radii, maintenance |
| Education / healthcare / cleanliness metrics | Affect happiness, demand, upgrades |
| Waste generation / backlog | Processing capacity + recycling priority districts |
| Districts + policies | Paint/erase, tax adj, energy/recycle/transit flags (**D**) |
| Service funding budgets | Budget panel toggles 70% / 100% / 130% |
| Disasters | Optional storms, floods, major fires (cooldowns) |
| Overlays | Fire/Police/Health/Edu/Waste/Crime/Districts under **V** |
| Save schema | **v2** — migrates v1 with empty services/districts defaults |

**Studio checklist:** Place Fire Station near homes → wait for fire toast → engine path on roads → resolve. Create district → paint → set tax via policies remote/UI. Raise/lower service funding in Budget. Save/load preserves civics & districts. Old Phase 1–6 cities load via migration.

**Limitations:** No full district policy editor UI (tax adj via `SetDistrictPolicies`); education is aggregate skill score (not per-citizen); coverage overlays approximate from civic radii client-side; Studio playtests not automated here.

## Phase 6 — Living city simulation

| Area | Status |
|------|--------|
| Central sim scheduler | Extended (tick id, history samples, speed pauses traffic/peds) |
| Population / housing | Gradual occupancy + utility **grace hysteresis** |
| Jobs / employment | Aggregate workforce (`pop × WORKFORCE_RATIO`) + smoothed job fill |
| Demand | Real factors + utilities / congestion / unemployment reasons |
| Happiness / land value | Traffic + transit accessibility wired in |
| City events | Server-side from real state, cooldowns, toast + City Overview |
| Pedestrians | Pooled presentation agents only (not authoritative) |
| Save schema | **Unchanged (v1)** — occupancy already saved; agents/events/history transient |

**Workforce model:** available workers = floor(population × `Config.WORKFORCE_RATIO`). Remaining residents are non-workers in this aggregate model (no per-citizen education yet).

**Studio tests:** Zone R→wait for buildings→confirm Pop rises gradually; cut power→status/outage after grace; add C/I jobs→employment stats consistent; deficit/congestion→events without spam; pause (speed 0)→sim + peds pause; save/load→occupancy restored, peds respawn.

**Not done:** per-citizen records, district editor, civic services, multi-tile footprints, Studio automated verification.

## Building visual overhaul

- **`BuildingDefs`** / **`BuildingVisualFactory`** / **`PlacementRules`**
- Views (V): occupancy, land value, status, zoning, density, happiness

---

## Project foundation (Phases 1–5)

Procedural city-building and management experience for **Roblox Studio + Luau**.

## Phase 17 — Stability, remote safety & release pass

See **[PHASE17.md](PHASE17.md)** for the source audit, remote validation and rate limits, aircraft input repair, verified tutorial steps, growth explanations, host-leave session behavior, and the Studio release checklist.

| Phase | Contents |
|-------|----------|
| **1** | Map, roads, zoning, buildings, money, camera, HUD |
| **2** | Population, jobs, demand, taxes/budget, happiness, land value |
| **3** | Electricity, water, sewage |
| **4** | Traffic, congestion, bus stops & routes |
| **5** | DataStore saves, session locks, milestones, tutorial, settings |

> Rojo project. Enable **Game Settings → Security → Enable Studio Access to API Services** for real DataStores. Without it, an in-memory fallback is used (saves do not persist across Studio sessions).

## Release status

The current source builds with Rojo and includes server-authoritative guest build permissions (default view-only), a JSON-encoded DataStore size guard, a state-verified city guide (road → residential zone → first home → supplied power → supplied water), and a live-data “Next” recommendation in the WHY panel. The game is **not ready for public release**: it still has one active shared city per server with three save slots, no large-city save compaction, and no Studio multiplayer/DataStore/device/performance evidence. Follow [PUBLISHING.md](PUBLISHING.md) and the test matrix in [PHASE17.md](PHASE17.md) before opening the experience publicly.

The static new-player walkthrough and prioritized retention plan are in [FUN_AUDIT.md](FUN_AUDIT.md). [PHASE17.md](PHASE17.md) includes a scored readiness review and draft store-page/art direction; `City Simulator` remains a working project label until an original public title is chosen.

Optional original/licensed art and audio needs are listed in [ASSETS_NEEDED.md](ASSETS_NEEDED.md). “City Simulator” is a working folder/project label, not a cleared public brand. Choose and review an original title before listing. The implementation uses procedural Roblox Parts and built-in fonts/materials; no imported reference screenshots, third-party game branding, or invented asset IDs are used.

---

## Phase 5 — Persistence & progression

### Ownership model
- **One shared city per server.**
- **First joiner is host** — their `UserId` keys the DataStore save.
- Guests join the host’s shared city in view-only mode by default. The host may enable building for the current session; **only the host’s save is written**.
- **Session lock** (`CitySimulator_Lock_v1`) prevents two servers from overwriting the same host save. Locks refresh while online and expire after ~90s without refresh.
- Failed loads **never** auto-save an empty city over existing data.

### Save schema **v4 / lazy v5** (`SaveBlobV1`)
Stores city metadata (including additive `ReleaseConfig.VERSION = "0.2.0"`), progression/settings, economy, roads, zones, utility conduits/facilities, buildings, transit, services, districts, terrain, traffic controls, policy, resource/trade/tourism state, environment, mega-projects, and landscaping. Ordinary cities stay on schema **v4**; schema **v5** (`SaveConfig.SCHEMA_VERSION = 5`) is written lazily only when a 2×2 large building is present (`ENABLE_LARGE_BUILDINGS = true`). Validation migrates v1–v4 schemas additively; a failed, corrupt, or unsupported-v5 load never overwrites the slot.

**Not saved:** interiors, vehicles, pedestrians, street furniture, path caches, utility component graphs, budget breakdown, or presentation state (all recomputed at runtime).

### Save lifecycle
1. Player joins → acquire lock → `GetAsync` → validate/migrate → clear world → restore → `worldReady` → sim starts  
2. Mutations mark **dirty** → autosave every **60s** if dirty  
3. Manual save (Settings) / PlayerRemoving / BindToClose  
4. Concurrent save guarded; lock verified before write  

### Studio configuration
1. Publish place (or local with API Services enabled).  
2. `rojo serve` → Connect → **Play**.  
3. Build something → wait for “Saved” / use **Settings → Save city now**.  
4. Stop Play → Play again → city should restore (with API Services).  

---

## Files created / modified (Phase 5)

**Created:** `SaveConfig.luau`, `ProgressionConfig.luau`, `SaveValidator.luau`, `SaveDataService.luau`, `ProgressionService.luau`  

**Modified:** `Types`, `Remotes`, `EconomyService`, `SimulationService`, `Road/Zoning/Building/Utility/Transit` (+ export/restore/clear), `init.server`, `UIController`, `init.client`, `README.md`

---

## UI additions
- Loading overlay until city ready  
- Top-bar save status (city · Host/Guest · Saved/Unsaved)  
- **Goals** panel (milestones)  
- **Settings** (UI sounds, manual save, replay tutorial)  
- Tutorial banner (Skip / Next)  

---

## Known limitations
- Shared-city co-op: guests do not have separate saves; each host owns three isolated personal save slots (`CitySimulator_City_v1`) selected from the title menu.
- Lock steal is TTL-based (not instantaneous failover).
- Memory fallback when DataStores unavailable.
- Performance (`StudioPerfHarness` + MicroProfiler) and mobile/gamepad checks are **Not run** in Roblox Studio here.
- `ReleaseConfig` keeps experimental systems (`ENABLE_ANALYTICS`, `ENABLE_MONETIZATION`, `ENABLE_EXTERNAL_ASSET_LOADING`, `ENABLE_LARGE_BUILDINGS`, `ENABLE_FACADE_STYLES`, `ENABLE_TOWER_INTERIORS`, `ENABLE_HUD_LAYOUT`) default `false`.
- No monetization.

---

## Release checklist
- [ ] API Services enabled on published place  
- [ ] Play Solo: new city → build → save → rejoin restores  
- [ ] Corrupt-save path does not wipe DataStore (manual fault injection)  
- [ ] Two Studio sessions same account: second cannot overwrite while lock held  
- [ ] Phases 1–4 smoke still pass  
- [ ] No Output spam on empty city  

## Tests not executed here
All Part 13 items (1–26) — run in Studio with API Services.

---

## Controls (quick)
`1–5` tools · `U` utilities · `T` transit · `B` budget · `N` city · `I` infra · **Goals** · **⚙** settings · `H` help
