# Building remake work log

Branch models/building-remake from d265883. Clean starting tree. Baseline Rojo build passed.
Create PROGRESS_F.md with these as checkboxes.

### Stage 1: Catalog audit (no code)

- [ ] 1.1 List EVERY building def: id, zone/category, levels, footprint, current Part count per level, and whether it is currently enterable.
- [x] 1.2 Build the coverage matrix: for each def, columns for exterior kit status, door position and facing, interior template, and enter/exit status.
- [x] 1.3 Decide which categories are enterable and which are not, with a reason each. Default: enterable = residential, commercial (shops, offices), industrial (office/entrance area only), civic and services (fire, police, clinic, hospital, schools, waste office), attractions and landmarks. Not enterable = roads, utilities, conduits, trees, terrain, bus stops, ghost or construction states. Show me the list.
- [x] 1.4 Find how a door and its entry prompt are positioned today versus the road-facing direction, and report mismatches.

### Stage 2: Modular exterior kit

- [ ] 2.1 Extend FacadeStyle and BuildingVisualFactory into a shared kit: podium or base, shaft or walls, facade bays with window rhythm, balconies, cornices, setbacks, roof types (gable, hip, flat with parapet, sawtooth for industry), rooftop equipment, signage, awnings, and an ENTRANCE module (door frame, stoop or steps, canopy) that every enterable type must use.
- [ ] 2.2 The entrance module is the single source of truth for the door position, facing, and the entry prompt anchor, so the visible door and the interactive door are always the same place and face the nearest road.
- [ ] 2.3 Deterministic from seed, def, level, district theme, and road-facing direction. No time, random values, or load order. Same building, same look every load.
- [ ] 2.4 Material and palette per district theme; distinct silhouettes by zone, density, and level. Lit windows at night using material or Neon swaps (no per-window lights). No z-fighting.
- [ ] 2.5 Part budget per building and per level (state the numbers); Low/Medium/High reduce detail; far buildings use a simplified representation; interior-facing details are not built until needed.
- [x] 2.6 Keep existing attributes and inspect data (status, occupancy, pollution score, utility tint, billboards, ArchTheme) unchanged.

### Stage 3: Remake every category (one commit per category)

- [ ] 3.1 Residential (house, row, low-rise, mid-rise as they exist).
- [ ] 3.2 Commercial (shop, store, mall-type).
- [ ] 3.3 Office.
- [ ] 3.4 Industrial.
- [ ] 3.5 Civic and services (fire, police, clinic, hospital, schools, waste).
- [ ] 3.6 Attractions, landmarks, and mega-project results.
- [ ] 3.7 The office tower pilot, only if its flag path is untouched and the large-footprint tests still pass; otherwise leave it and report. After each category, run the simulation-equivalence test and the Part-budget test.

### Stage 4: Interiors for every enterable type

- [ ] 4.1 One deterministic interior template per enterable category, generated on demand from the building seed and type, using bounded Part counts: residential (entry, living area, rooms), shop (counter, shelves, storage), office (reception, desks, meeting room), industrial (office and lobby), civic (reception plus a type-specific room: fire bay area, police desk, clinic or hospital ward, classroom), attraction (atrium).
- [ ] 4.2 The interior's exit pad and spawn point are derived from the entrance module so entry and exit always match the exterior door.
- [ ] 4.3 Lighting matching time of day, signage matching the building, door and fade transition honoring reduced motion, bounded ambient NPCs reusing existing citizen presentation (skippable on Low).
- [ ] 4.4 Show only real data (jobs, filled jobs, open/closed, occupancy, service capacity) from existing services; nothing invented, no free money.
- [ ] 4.5 Generate and destroy interiors through existing InteriorService paths; clean up when empty; quality-tier and cull detail.
- [ ] 4.6 If generation fails, the player stays outside with a plain-language message.
- [ ] 4.7 Interior HUD (building name, floor, Exit) with Theme tokens.

### Stage 5: Entry and exit reliability

- [ ] 5.1 Entry via ProximityPrompt, the F key, and a 44x44 px touch button near the door; exit via exit pad, an always-visible Exit button, and a key.
- [ ] 5.2 Confirm the existing remote validation covers: type, range, NaN/inf, building exists and is enterable, distance to the door, not already inside, per-player rate limit. Report gaps; fix without adding remotes, or hard stop.
- [ ] 5.3 Demolish while occupied evacuates first. Host leave evacuates then shows guests the session-end screen. Respawn, death, disconnect, mode change, and server shutdown return the player outside. Saves write no interior state.
- [ ] 5.4 Trap-check list: every way a player could get stuck inside or outside, with its failsafe.

### Stage 6: Tests, measurement, and docs

- [ ] 6.1 Lune tests: simulation-equivalence for every def; seed determinism; Part budgets per level and tier; entrance position and facing match the interior exit; coverage matrix (every enterable def has a template and an exit); cap enforcement. Mark Roblox-API tests Studio-only.
- [ ] 6.2 Studio-only counters (RunService:IsStudio()) for Parts per building type and interiors.
- [x] 6.3 Add to TEST_PLAN.md (all "Not run"): enter and exit every building type, enter/exit spam, two players inside, demolish while occupied, host leave while inside, respawn inside, cap reached, mobile touch entry, Low tier Part counts, flag ON vs OFF look, old save with flag ON and OFF.
- [x] 6.4 Update BUILDING_VARIANTS.md, QUALITY_SCORECARD.md (verified items only), PUBLISHING.md, ASSETS_NEEDED.md (optional mesh assets, with licensing notes), and RELEASE_NOTES.md.

## Coverage matrix

Zoned model names in BuildingDefs are presentation variants, with six seed buckets per zone. The simulation definitions use zone and level. Civic and tourism catalog IDs retain their existing meaning. Baseline zoned Part counts vary with level, seed, theme, frontage and the existing facade flag. BUILDING_VARIANTS.md has the prior tier ceilings and new detail counts. Full baseline measurements are Not run.

| Existing def or family | Levels / footprint | Baseline Parts | Exterior pilot and orientation | Interior and current entry |
|---|---|---|---|---|
| Residential | 1–5 / 1×1 | Varies by level and seed | Added trim and glazed bays; existing road-facing entrance | Home at 1–2, Apartments at 3–5. Existing prompt and exit. |
| Commercial shops | 1–3 / 1×1 | Varies by level and seed | Canopy, signage and bays; existing road-facing entrance | Shop. Existing prompt and exit. |
| Commercial offices | 4–5 / 1×1 | Varies by level and seed | Cornice and glazed bays; existing road-facing entrance | Office. Existing prompt and exit. |
| Industrial | 1–5 / 1×1 | Varies by level and seed | Sawtooth accents and roadside canopy | Flag-on factory office reuses Office and the existing entry/exit path. |
| FireStation, PoliceStation | Single stage / 1×1 | 3 each | Roadside kit | Fire bay and police reception planned. Entry blocked. |
| Clinic, Hospital | Single stage / 1×1 | 3 each | Roadside kit | Clinic or ward planned. Entry blocked. |
| ElementarySchool, HighSchool, University | Single stage / 1×1 | 3 each | Roadside kit | Classroom planned. Entry blocked. |
| WasteDepot, RecyclingCenter, WastePlant | Single stage / 1×1 | 3 each | Roadside kit | Visitor office planned. Entry blocked. |
| Museum, Landmark, Stadium, ConventionCenter | Single stage / 1×1 as direct attractions | 1 each | Roadside kit | Atrium planned. Entry blocked. |
| SmallHotel, StandardHotel, LuxuryHotel | Single stage / 1×1 | 2 each | Roadside kit | Lobby planned. Entry blocked. |
| CityPark | Single stage / 1×1 | 1 | Base detail, no canopy | Outdoor. |
| Mega Stadium, Landmark, ConventionCenter, UniversityCampus, CentralPark | Staged / 2×2 except Landmark 1×1 | 1 scaffold, then destination def | Destination uses the corresponding civic or tourism kit on completion | Same as resulting def. Construction site has no interior. |
| office_tower_2x2 | Level 5 / 2×2 | Existing pilot budget | Existing rotation and exterior preserved | Existing separately flagged lobby and office lift. |
| Roads, utilities, conduits, trees, terrain, bus stops, ghosts | Existing infrastructure footprints | Varies | Outside building kit | No interior. |

The existing zoned door anchor is attached to the visible leaf and points along the model's road-facing vector. Its search checks nearby road offsets at build time. Rebuilt roads and the nearest-road tie cases still require Studio review. Civic and tourism shells had no paired door/prompt. The new canopies are visual and their models still have no interactive entrance.

## Trap checks and hard stops

- Missing/rebuilt room, out-of-bounds character, respawn or death. Existing InteriorService watchdog or pending exterior return.
- Occupied demolition. Existing BuildingService before-demolish hook evacuates zoned rooms. Civic and tourism have separate removal and restore paths and need equivalent hooks before entry can be offered.
- Mode switch, guest departure, host departure and shutdown. Existing zoned lifecycle releases membership and uses the stored exterior return. Studio confirmation pending.
- Generation error and capacity rejection. Existing generation pcall reports failure before entering. Existing limits stay 3 rooms / 8 occupants, or 1 / 4 on Low.
- Existing remotes still check type, proximity, mode, membership, and rate. This branch adds no remotes.
- Full exterior replacement, entrance extraction, distinct civic/attraction room templates, distance simplification, and live Part counts remain incomplete. The tower and infrastructure are retained. No network or external asset imports were used.

## Local output

    Building project 'CitySimulator'
    Built project to CitySimulator.rbxlx
    Compiled 96 Luau source files.
    Architecture: 330 catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior
    10 local test suites passed.
    StyLua exit 0
    Selene exit 1: 0 errors, 126 warnings, 0 parse errors
    luau-analyze shared/server/client exit 1: Unknown require: unsupported path

Selene and Luau analyzer remain blocked as clean gates. Full tool output is under .tools/building-remake. The before/after Git comparison of Config, ServiceConfig, EconomyConfig, MegaProjectConfig, UtilityConfig, BuildingService, SimulationService, EconomyService, SaveDataService, SaveValidator, and Remotes exited 0. This verifies source parity, while the requested per-definition runtime simulation-equivalence test remains incomplete.

Local steps completed include the catalog audit, bounded detail kit, zoned/civic/tourism integration, the flag-gated factory office pilot, automated detail-kit checks, and the documentation updates. Unchecked queue entries track incomplete or Studio-dependent criteria. Studio and live runtime are Not run. Follow TEST_PLAN.md in order.
0756a9d test: exercise architecture budgets and flag-off behavior
dacccd0 feat: add attraction and completed project details
4e7e5fe feat: add civic architectural details
dc3c982 feat: decorate zoned buildings and pilot factory office entry
071ed63 feat: add flag-gated modular building details
