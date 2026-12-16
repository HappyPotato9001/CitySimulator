# City Foundry — Roblox Publish Checklist

Use this checklist before clicking **File -> Publish to Roblox** on `CitySimulator.rbxlx`.

## 1. Production Flag Review (`src/shared/ReleaseConfig.luau`)
Turn off Studio-only test harnesses before shipping live servers:

| Flag | Production Value | Purpose |
| --- | --- | --- |
| `ENABLE_SCALE_PROBE` | `false` | Studio-only R15 dummy scale test (`StudioScaleProbe`) |
| `ENABLE_EXPRESS_PREVIEW` | `false` | Studio-only north-edge preview track loop |
| `ENABLE_PILOT_ENTRANCES` | `false` | Optional entrance debug flag (default `false` in `AGENTS.md`) |
| `ENABLE_TRAINS` | `true` | Full 10-train fleet, multi-train signals & Cab POV |
| `ENABLE_BUILDING_REMAKE` | `true` | Detailed architectural building models |
| `ENABLE_PUBLIC_INTERIORS` | `true` | Walkable interiors for public buildings in Citizen mode |
| `ENABLE_LIVING_NEIGHBORHOODS` | `true` | Resident outings, destination activities, and return trips |
| `ENABLE_LOCAL_ECONOMY` | `true` in the local release candidate | District curb and delivery policies and local road freight |
| `ENABLE_TOWER_INTERIORS` | `false` | Upper-floor office tower interiors |
| `ENABLE_HUD_LAYOUT` | `false` | Adaptive docked HUD layout |
| `ENABLE_FACADE_STYLES` | `false` | Procedural facade variation across zones |
| `ENABLE_LARGE_BUILDINGS` | `false` | 2×2 Office Tower buildings (uses save schema v5+) |
| `ENABLE_PUBLIC_LOBBY` | `true` | Grand Plaza hub server queuing players into private reserved city instances |
| `ENABLE_STUDIO_LOBBY_PREVIEW` | `false` | Studio-only lobby preview flag (keep `false` in production) |

> Keep `ENABLE_ANALYTICS = false`, `ENABLE_MONETIZATION = false`, and `ENABLE_EXTERNAL_ASSET_LOADING = false` until you add and test your own verified Roblox GamePass / DevProduct / Sound IDs.

## 2. Roblox Studio Game Settings
1. **Security -> Enable Studio Access to API Services:** Turn **ON** only in a separate private test experience when testing persistent 3-slot DataStore saves from Studio.
2. **Avatar -> Avatar Type:** Set to **R15** (Standard) for proper Citizens/Train boarding & interiors.
3. **Places / Server -> Max Players:** Set **6–8 players** per server (host owns the active city; guests explore and drive trains).
4. **Lighting -> Technology:** Recommended `ShadowMap` or `Future` (client `EnvironmentController` applies `CityBloom`, `CityColorCorrection`, and `CitySunRays` automatically).

## 3. Storefront Presentation (Best Screenshots & Player Hooks)
- **Thumbnail 1 (Hero Action Shot):** Spawn a 3-car express or high-speed train elevated along your downtown skyline with the coastal bay and distant mountains behind it.
- **Thumbnail 2 (Driver POV):** Enter **Drive Train (`F`)** in first-person Cab view showing the live 3D glass cockpit, windscreen HUD speed tape, and city skyline ahead.
- **Thumbnail 3 (Sunset / Night Glow):** Toggle time-of-day to dusk/night or Winter snowfall to capture lit skyscraper windows (`CityWindowGlow`), streetlights, and glowing train headlamps.
- **Game Title & Description Hooks:** Highlight building a living coastal city through 4 seasons, unlocking 10 City Ranks & Development Tree tech, upgrading civic hubs, and exploring every street, shop, and train cabin in **Citizen mode (`M`)**.

## 4. Pre-Publish Studio Smoke Tests (**Not run** until executed live in Studio)

- [ ] **Living Districts and local deliveries:** Follow [the neighborhood test](TEST_PLAN.md#living-districts--local-economy). Verify touch painting and policy changes, freight detours, owner and guest permissions, save/rejoin, and a large-city profile before enabling public access.

- [ ] **Player scale (`0.61x` R15) & building proportions:** Complete the scaled spawn, Citizen movement, and street/civic/doorway checks in [TEST_PLAN.md](TEST_PLAN.md#character-scale--building-proportions) and [Player-scale release checks](TEST_PLAN.md#player-scale-release-checks).
- [ ] **Public Lobby Plaza, Co-Op Parties & Return-to-Lobby:** Join the live Grand Plaza lobby server, queue at a Departure Gate, test `Cancel queue`, host/join a Co-Op party, enter a reserved city, and click **Return to Lobby** to verify clean save-before-teleport.
- [ ] **Modular civic upgrades, 4-season weather, Dev Tree & Policies:** Complete the upgrade annex, Winter snow/tint, prerequisite unlock, and policy toggle checks in [TEST_PLAN.md](TEST_PLAN.md#cities-skylines-2-mechanics-upgrades-seasons-dev-tree--policies).
- [ ] **Title Menu Quick-Start:** Launch Play Solo, verify scenic coastal flyover camera behind the menu, click `Play Now — Start Your First City` (or `Continue <City>`).
- [ ] **10-Tier City XP, Rank-Up Grants & Development Tree:** Check `Lv.1 · Tiny Village` XP bar under Demand, build roads/zones/utilities, and verify XP advances, celebration banner + Rank cash award trigger on level-up, Development Points spend in Progression, and Roblox `leaderstats.Rank` mirrors `Lv.X <Title>`.
- [ ] **Inline Demand Factors & CityPulse Feed:** Verify strongest live R/C/I factor displays inside the Demand card and `CityPulse` (`+`/`-`) updates live with utility warnings, traffic, seasonal weather, policy reactions, and `#Rail` posts.
- [ ] **Unified Info Views (`I`):** Click `Info Views (I)` or press `I`, toggle `Power`, `Water`, `Sewage`, `Traffic`, `Land value`, `Zoning`, and confirm active button highlighting + `Off` resets overlays cleanly.
- [ ] **Starter City & Celebration Feedback:** Place road + zone + power/water, confirm floating `+$` / `-$` popups appear cleanly and the `"First Steps"` Celebration Banner slides in when unlocked.
- [ ] **Multi-Train & Fleet + Ticket Fares:** Build track + 2 stations, spawn 2 trains (snapped green preview ghost), confirm terminal arrivals award ticket fares (`+$` popup), drive 1 train (`F`), swap cabs (`R`), orbit (`V` -> `Right-Click`), and exit beside the train (`F`).
- [ ] **Leaderstats & Autosave:** Verify `Cash`, `Population`, and `Rank` update cleanly and reloading a saved city preserves rail tracks, buildings, modular civic upgrades, unlocked tech, and active policies.
