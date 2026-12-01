# Quality and release scorecard

Ratings describe the source and evidence available in this workspace, not a Roblox Studio certification.

| Area | Score | Evidence and limits |
|---|---:|---|
| Code quality | 3/5 | StyLua formatting passes, Selene has 0 errors, and pure slot/migration checks pass; analyzer output lacks Roblox definitions/instance mapping. Studio tests remain unrun. |
| Tooling | 3/5 | Rojo 7.7.0 builds the place. StyLua 2.6.0, Selene 0.32.0, Luau analyzer 0.748, and Lune 0.11.1 are repo-local from checksum-verified official archives; no Wally manifest/dependency exists. |
| UI consistency | 3/5 | Shared `Theme` & `Components` tokens govern panels, touch hold tooltips, empty/loading states, and `>= 44×44` touch targets (dead `LegacyToolHosts` removed); visual states and device sizes remain unverified in Studio. |
| World visuals | 3/5 | Procedural roads/buildings/vehicles with vehicle Model pooling, `StreetFurniture` & traffic quality-tier caps, cached window-glow culling, and default-OFF `FacadeStyle` LODs (`BUILDING_VARIANTS.md`); Studio MicroProfiler metrics remain unrun. |
| Accessibility | 2/5 | Colorblind-safe overlay palettes, reduced-motion flash suppression, `CoreUISafeInsets`, `>= 44×44` controls, two-finger touch pan, and Settings Gamepad disclosure exist in source; real-device/screen-reader checks remain unrun. |
| Security | 3/5 | Server remotes have rate/payload/permission gates, save locks/size checks, and fail-closed name filtering including legacy saves; Studio multiplayer/fuzz tests remain unrun. |
| Documentation | 4/5 | Current release guidance, agent/contributor rules, architecture, skill inventory, remote audit, assets, and release notes are documented; phase history remains partially historical. |
| Release readiness | 2/5 | Three-slot menu, index/lease, migration, and slot-only save routing are implemented and Rojo builds; all Roblox Studio/DataStore/device/performance evidence remains unrun. |

Studio verification is tracked in `TEST_PLAN.md` and `release/LISTING.md`; every Studio row currently starts as **Not run**. Lune passes all 8 pure-logic suites (`FacadeStyle`, `FirstCityRules`, `InteriorRules` 25, `LargeBuildingRules` 14, `SaveValidator` 23, `SlotDeletionCore` 17, `SlotMigrationCore` 27, `SlotStorageCore` 28 checks). Offline repo-local Selene (`roblox.yml`) reports 0 errors and 126 warnings; StyLua `--check` exits 0; `luau-analyze 0.748` passes with 0 errors on pure non-Roblox shared modules and `FacadeStyle`/`FirstCityRules` tests. All 69 remotes (58 RemoteFunctions + 11 RemoteEvents), server caps, `TextService` filtering, DataStore budget checks, graceful `BindToClose` shutdown, and presentation tier optimizations (`StudioPerfHarness`, default-OFF `ReleaseAnalytics`, `Log`) have been implemented and statically checked; Studio multiplayer, fuzzing, DataStore, MicroProfiler, and `StudioSaveSizeHarness` runs remain **Not run**. Version `0.2.0` marks source implementation only, not Roblox Studio release approval.

## Known issues

### Blockers

- The complete slot/menu implementation has not been exercised in Roblox Studio; DataStore integration, migration, locks, soft delete, loading failure, multiplayer, and shutdown checks are still **Not run**.
- Roblox Studio Play Solo, host/guest multiplayer, API/DataStore round trip, old-save migration, and host-leave failure behavior have not been run here.
- Mobile/tablet layout, safe areas, touch target sizes, and desktop/mobile performance have not been measured.
- `StudioPerfHarness` (`RunService:IsStudio()`) and Low/Med/High presentation tier caps exist in source, but Studio MicroProfiler FPS/memory captures are still **Not run**.
- Luau analyzer 0.748 without Roblox definitions or Rojo mapping reports cascading unknown globals/types and unsupported `script` require paths; reliable static type diagnostics remain outstanding.

### Should fix

- Make pure grid/save validation tests runnable with Lune; the slot/index/migration core tests now run, while the Studio harness still includes Roblox-only grid/save validation and needs an adapter split.
- Complete the remaining blocked items from Prompt B under dedicated review: mobile `visualQuality = 1` save default (`SaveValidator.luau`) and replacing verbose transaction prints in `EconomyService.luau` / `SaveDataService.luau` via `Log.luau`.
- Add an optional boot-health summary banner if non-core services fail to initialize on startup.
- Add Roblox Engine type definitions to clear standalone `luau-analyze` global warnings on Roblox-API scripts, and extract `tests/StudioSelfTests.server.luau` grid assertions into Lune.

### Acceptable for this build

- `ENABLE_ANALYTICS` (`ReleaseAnalytics.luau`), `ENABLE_MONETIZATION`, `ENABLE_EXTERNAL_ASSET_LOADING`, `ENABLE_LARGE_BUILDINGS`, `ENABLE_FACADE_STYLES`, `ENABLE_TOWER_INTERIORS`, and `ENABLE_HUD_LAYOUT` all default `false` in `ReleaseConfig.luau`. Keep disabled until separately reviewed and tested in Studio.
- The project label is provisional. Select and clear an original public title and creator-supplied listing art before opening the experience.

## Five Studio checks before any public launch

1. In a separate published test experience, enable API Services and verify new save → build → manual save → server stop → rejoin restores the city; confirm corrupt/unreadable data never gets overwritten.
2. Start a server with two clients; verify guest view-only by default, host opt-in permissions, host-only save/economy actions, and the agreed host-leave save-and-end behavior.
3. Run invalid remote payload cases (NaN/infinity, invalid kinds, oversized/deep tables, out-of-map cells, guest forbidden calls) and confirm no mutation or unhandled server error.
4. Verify new and legacy city/district/transit names are filtered, and that a filtering failure uses safe text or rejects the new name.
5. Test representative phone, tablet, and desktop sizes; then profile small/medium/large cities with MicroProfiler and record instance count, server tick time, client FPS, and memory.




### Phase 18 interior evidence

Single-cell residential and commercial interiors have bounded room generation, server-validated entry, and a persistent Exit control. Lune passed 20 pure checks. Studio performance, touch/device handling, multiplayer evacuation, and Return to Menu remain **Not run**. See [PHASE18.md](PHASE18.md) for scope, capacity, estimated Parts, and remote validation.

### First-session evidence

Provisional source-only scores: first-minute clarity **3/5**, core loop **3/5**, feedback **3/5**, and progression **3/5**. Lune verifies guide conditions, the first-home rule, hint selection, and common placement messages. The first-home timing, one-handed touch controls, recovery outcomes and uncoached play remain **Not run**. See [FIRST_CITY.md](FIRST_CITY.md).
