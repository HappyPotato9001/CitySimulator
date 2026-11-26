# Phase 10 — Visuals, weather & immersion

## 1. Summary of improvements

- **Procedural buildings:** Road-facing entrances/storefronts, district `ArchTheme` materials/heights, window glow + night signs, seeded `styleSeed` stability.
- **District themes:** Suburban, Traditional, Modern, Downtown, Industrial, High Street, Historic — affect **new** buildings and streetscape density; theme cycle on **D** districts toolbar.
- **Street furniture:** Sparse sidewalks, lights, trees, benches, crosswalks; rebuild via Settings; toggleable; night lamp glow.
- **Day/night:** Server `dayPhase` → client Lighting/Atmosphere; streetlights + window glow at night.
- **Weather:** Clear / Cloudy / Rain / Heavy Rain / Fog / Storm with gradual client visuals; rain slows roads via `roadSpeedMult` (no arbitrary money penalties).
- **Vehicles:** Wheels, headlights/taillights on existing traffic agents; weather speed mult.
- **Pedestrians:** Varied colors/scale/speed, head silhouette, quality-capped pool (presentation only).
- **Camera / UI:** Camera speed + reduced motion; Settings quality/weather/furniture; top-bar weather readout; richer building inspect.
- **Save:** Optional `environment` prefs + Phase 10 `PlayerSettings` fields; schema remains **v4** (backward compatible).

## 2. Created / modified files

### Created
| Path | Role |
|------|------|
| `src/shared/VisualConfig.luau` | Themes, weather, quality caps, furniture limits |
| `src/server/Services/EnvironmentService.luau` | Authoritative day phase + weather |
| `src/server/Services/StreetFurnitureService.luau` | Road-aligned sparse furniture |
| `src/client/Controllers/EnvironmentController.luau` | Lighting, rain, night glow |
| `PHASE10.md` | This deliverable |

### Modified (key)
| Path | Change |
|------|--------|
| `BuildingVisualFactory.luau` | Themes, facing, glow attributes |
| `DistrictService.luau` | `ArchTheme` policy |
| `TrafficSimulationService.luau` | Wheel/light visuals, weather speed |
| `RoadService.luau` | Furniture dirty on road changes |
| `CitizenPresentationService.luau` | Variety + quality caps |
| `CameraController.luau` | Speed / reduced motion |
| `UIController.luau` | Settings, env label, theme button, inspect |
| `init.client.luau` / `init.server.luau` | Bootstrap Phase 10 |
| `SimulationService.luau` | Env tick, furniture lights, snapshot |
| `SaveDataService.luau` / `SaveValidator.luau` / `Types.luau` / `Remotes.luau` | Persist settings + env |

## 3. Roblox Studio setup

1. Keep **Rojo** connected (`rojo serve`) or open the built `CitySimulator.rbxlx`.
2. Play Solo (or Start Server + Client).
3. Confirm Output: `[EnvironmentService]`, `[StreetFurnitureService]`, `[EnvironmentController]`, `[Client] Ready — Phase 10`.
4. Place roads/zones; wait for buildings; open **Settings** (gear / settings control already in HUD).
5. Cycle weather override; watch top-bar `Clear · Day` → rain/fog; night cycle (~3 min real at speed 1 for full day — see `VisualConfig.DAY_SECONDS_REAL`).
6. **D** → New District → Paint → Theme button (applies to selected/first district; **new** buildings only).
7. Settings → Rebuild street furniture after large road edits if needed.

## 4. Assets to import manually

**None required.** All visuals use Parts + built-in materials/particles.

Ambient audio is **config-ready but off by default** (`ambientAudio = false`). Do not invent SoundIds — add licensed IDs in `VisualConfig` / `EnvironmentController` later if desired. Missing audio must not block play (current build has no hard audio dependency).

## 5. Test checklist

| Test | Expected |
|------|----------|
| Building categories / levels | Distinct facades; higher level → more detail; seed stable across rebuilds |
| District theme | New builds match theme; existing not destroyed on theme change |
| Furniture align | Lights/trees on road cells; no blocking CanCollide on furniture |
| Vehicles | Follow roads; wheels/lights present; rain reduces speed slightly |
| Peds | Bounded count; cleanup on trip end; no economy effect |
| Day/night | Smooth ClockTime; lamps/windows at night |
| Weather | Gradual rain/fog; override in Settings; Auto resumes weights |
| Settings persist | Host save/load restores quality flags + optional weather override |
| Phases 1–9 | Economy, utilities, traffic, services, trade/tourism still work |
| Multiplayer | Guests cannot persist settings/weather; host-only saves |

## 6. Performance / quality

| Quality | Ped cap | Rain | Window glow sample | Furniture |
|---------|---------|------|--------------------|-----------|
| Low (1) | 15 | ×0.4 | off-ish / lighter | reduced rebuild caps |
| Medium (2) | 40 | normal | ~200 windows | default |
| High (3) | 55 | ×1.15 | ~400 windows | default |

Recommend **Medium** for Studio playtests. Furniture is sparse (`EVERY_N_CELLS`). Rain is camera-local emitter only.

## 7. Known limits / incomplete

- Pedestrians are **Parts**, not full R15 animation rigs (Idle/Walk approximated by motion).
- No per-window PointLights (Neon materials only — performance).
- Ambient city audio not shipped with asset IDs.
- Theme change does **not** auto-regenerate existing building models (by design).
- Cinematic follow-camera / district flyover not fully separate modes (standard city camera + focus via selection).
- Snow omitted (art/perf budget).

## 8. Tests actually performed

| Test | Result |
|------|--------|
| `rojo build -o CitySimulator.rbxlx` | **Passed** (exit 0) |
| Static integration of remotes/services/client bootstrap | **Verified in source** |
| Live Roblox Studio Play Solo (day/night, weather particles, furniture spawn, ped pool) | **Not run in this session** — requires Studio with Rojo sync |
| DataStore round-trip with Phase 10 fields | **Not run** — use Studio + API Services |
| Multiplayer guest restriction | **Code-path verified**; live MP not run |

Manual Studio pass recommended using the checklist in §5.
