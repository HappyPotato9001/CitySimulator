# City Foundry Store Listing, Art Briefs & Release Test Matrix

**Working title:** **City Foundry** *(provisional original title — verify trademark clearance before public Roblox launch; never reuse third-party city-builder names)*
**Version:** `1.0.0` (`src/shared/ReleaseConfig.luau`)
**Release verdict:** Private test experience only until Studio/DataStore/device checks pass.

---

## Store Page Copy

**Short tagline:**  
Build thriving neighborhoods block by block, wire power and water, and walk your own streets in first or third person.

**Experience description:**  
Start on a clean valley grid and turn your first road into a living city:
- **Plan & build:** Lay local streets, avenues, bridges, and one-way roads; paint Residential, Commercial, and Industrial zones; expand civic services with modular wings and rooftop annexes, plus funding, budgets, and citywide ordinances.
- **Grow through seasons & tech:** Unlock 10 City Ranks and invest Development Points across Transit, Utilities, Services, and Economy nodes while navigating a 4-season weather & temperature cycle.
- **Keep the lights on:** Connect power plants, water towers, and sewage treatment lines, then track live Info Views, RCI demand factors, and CityPulse citizen reactions as neighborhoods level up.
- **Keep shops stocked:** Connect industry to shops by road. Set curb parking and delivery hours by district, then inspect how the changes affect deliveries and store stock.
- **Step onto your streets:** Switch from Manager camera to player-scale Citizen, Drive, or Fly modes—walk into homes, shops, and civic halls, drive city vehicles, or operate commuter and express passenger trains.
- **Build your own city:** Ready up in the public lobby to open a private city server, then choose from three independent city slots.

*Controls note: Mouse/keyboard and landscape touch supported; Gamepad supports menus, Citizen movement, and camera zoom/rotate (grid placement cursor is not yet supported on Gamepad).*

---

## Icon & Thumbnail Art Briefs (No Invented Asset IDs)

Existing placeholder geometric art generated from Parts/shapes lives at [icon.png](icon.png) and [thumbnail.png](thumbnail.png) (0 external assets or fake IDs). For Creator Dashboard production art:

1. **Square Experience Icon (512×512 PNG — `release/icon.png` brief):**
   - **Subject:** Minimalist isometric city block silhouette—two warm-lit residential townhouses beside a terraced mid-rise roof, fronted by a clean teal avenue stripe against a deep slate-indigo twilight sky (`#0F172A` to `#1E293B`).
   - **Focal contrast:** Amber window glow (`#F59E0B`) and muted emerald roof accents (`#34D399`) crisp even at 64×64 mobile thumbnail scale. No cramped text inside the square frame.
2. **16:9 Cover Thumbnail (1920×1080 PNG — `release/thumbnail.png` brief):**
   - **Foreground / Midground:** Wide three-quarter diorama shot of a growing waterfront block: pitched houses on a tree-lined street, corner awning shop with warm doorway light, crossing yellow bus, and clear directional road markings leading into a small commercial plaza.
   - **UI Overlay Zone:** Keep the lower-left and top-right corners uncluttered for Roblox overlay badges; reserve clean upper-left sky for the bold **"CITY FOUNDRY"** geometric sans wordmark. Pair cover art with an actual unedited Studio screenshot once verified.

---

## 30-Second Trailer Storyboard (Studio Capture Shot List)

| Time | Shot | Action / Camera | Caption / Beat |
|---|---|---|---|
| `0:00–0:05` | Wide establishing pan over blank green map | Hover & drag first Local road + adjacent green/blue lots; instant cost preview | *"Start with one road."* |
| `0:05–0:11` | Isometric timelapse across 1–2 ticks | First houses pop in with pitched roofs; add Small Power Plant + Water Tower + lines | *"Power every block."* |
| `0:11–0:17` | Dusk transition (`ClockTime` dusk) + traffic | Streetlights and windows glow across avenues; buses and cars cruise intersections | *"Watch the city come alive."* |
| `0:17–0:24` | Seamless Manager → Citizen / Drive transition (`M`) | Player walks onto sidewalk, enters lit corner shop (`F`), hops into personal car | *"Walk, drive, or fly through what you built."* |
| `0:24–0:30` | Slow pull-back over sunlit skyline + District arch themes | Clean hold on city diorama + *"City Foundry — Build. Connect. Step Inside."* title card | End slate |

---

## Release Test Matrix (`1.0.0` Candidate)

Local checks and the Studio district smoke test are recorded below. The larger-city, device, multiplayer, and DataStore checks stay pending where indicated.

| Test | Platform | Expected | Status |
|---|---|---|---|
| `rojo build default.project.json -o CitySimulator.rbxlx` | Windows CLI | Place file compiles cleanly (`exit 0`) | **Passed** |
| `luau-compile.exe --null` (`142` files in `src/`) | Windows CLI | Zero Luau compilation errors | **Passed** (`142/142`) |
| `.tools/stylua.exe --check src tests` | Windows CLI | Zero formatting diffs across `src` and `tests` (`exit 0`) | **Passed** |
| `.tools/selene.exe` on non-pinned `src/` (`135` files) | Windows CLI | Zero lint, warning, or parse errors | **0 errors, 0 warnings** |
| `.tools/luau-analyze.exe` (pure shared modules) | Windows CLI | Clean static types on pure non-Roblox modules (`exit 0`) | **Passed** |
| Lune suites (`tests/*.test.luau`, 45 suites) | Lune 0.11.1 | `45/45` suites pass (`CityDemographicsRules`, `PublishReadinessAudit`, `AircraftSignalInteriorPolish`, `BuildingVisualUpgrades`, `WorldInfrastructurePolish`, `LobbyQueue`, `CitySkylines2Mechanics`, `CityDashboardRules`, `SaveValidator`, `StreetVehicleScale`, `LivingNeighborhoods`, `PilotEntranceBaseline`, `RailModelRules`, `FirstCityRules`, `Slot*`) | **Passed** (`45/45`) |
| `release/icon.png` (512×512) & `release/thumbnail.png` (1920×1080) | Windows CLI | Valid PNG images matching Creator Dashboard dimensions | **Passed** |
| District policies and comparison panel | Studio Play Solo | Create and paint a district, preview and apply policies, scroll and reverse a policy on the iPhone 7 landscape preset | **Passed** for the temporary city |
| `UI` touch targets (`>= 44×44`), tooltips hold-reveal, empty states | Roblox Studio (Phone / Tablet) | No clipped/sub-44px buttons; hold reveals tooltip; empty charts/lists readable | **Not run** |
| Touch camera pinch zoom & two-finger pan with active placement tool | Roblox Studio (Phone Emulator) | Two-finger pan & pinch zoom work without triggering tile placement | **Not run** |
| Colorblind overlays & reduced motion preference | Roblox Studio (Desktop / Tablet) | Palette distinguishable without hue alone; zero flashes/tweens on reduced motion | **Not run** |
| Gamepad focus navigation & right-stick camera + Settings disclosure | Roblox Studio (Controller) | Menus navigate & activate; unsupported cursor actions clearly noted | **Not run** |
| Quality tiers Low/Med/High + `StudioPerfHarness` (`small`/`medium`/`large`) | Roblox Studio (Client + Server) | Visual vehicle/ped/furniture/glow counts scale down cleanly at Low tier; zero leaked connections | **Not run** |
| MicroProfiler 60s captures (`Small` / `Medium` / `Large` × `Low` / `High`) | Roblox Studio (Ctrl+F6) | Server tick & client frame times recorded without unbounded growth | **Not run** |
| First 10 minutes fresh Slot 1 + uncoached observer walkthrough | Desktop & Phone (`FIRST_CITY_OBSERVER.md`) | First home in ~60–90s; plain rejections mark blocking tile; day-120 disaster grace | **Not run** |
| Multi-client Host/Guest permissions, Slot DataStores, `BindToClose`, `ReleaseAnalytics` | Private Published Test Place | Host saves isolated per slot; guests restricted; `ReleaseConfig` kill-switches OFF cleanly | **Not run** |

**Release command:**  
Run `pwsh -File release/Test-Release.ps1` from the repo root to re-verify local builds and PNG assets, then complete the manual [publishing checklist](../PUBLISHING.md) and [TEST_PLAN.md](../TEST_PLAN.md) before public release.

## Listing options

- City Foundry
- Borough Workshop
- District by District

**Short description**  
Build a neighborhood from its first road, then walk through the city you created.

**Long description**  
Lay out streets and zone land for homes, shops and industry. Connect power and water, check what your neighborhood needs, and watch buildings grow as residents move in. Switch to Citizen mode to explore your streets and visit homes, shops and offices. Invite friends into your shared city when you want company.

**Suggested tags**  
City builder, management, sandbox, simulation, co-op.

## Art brief and trailer

- **Icon:** Make one intersection and its neighboring blocks recognizable at small sizes. Use simple building silhouettes, generous margins and readable contrast.
- **Thumbnail:** Frame an original neighborhood from road level, with sidewalks, homes and visible city traffic. Use a verified gameplay capture for the supporting image and keep the HUD readable.
- **30-second trailer:** 0–5 seconds place the first road. 5–12 seconds zone homes and connect utilities. 12–18 seconds show a block growing. 18–25 seconds switch to Citizen and step inside a shop. 25–30 seconds show the neighborhood at dusk and end on the approved title.
