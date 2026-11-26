# Quality and release scorecard

Ratings describe the source and evidence available in this workspace, not a Roblox Studio certification.

| Area | Score | Evidence and limits |
|---|---:|---|
| Code quality | 2/5 | Services and shared modules exist with typed public APIs and a hardened bootstrap; a formatter/linter/analyzer were unavailable, so Luau diagnostics and broad cleanup remain outstanding. |
| Tooling | 2/5 | Rojo 7.7.0 builds the place. StyLua check found a Luau parse error in SimulationService; fixed and Rojo build passed. Formatting remains incomplete, then lint and static analysis are pending. No Wally manifest/dependency exists. |
| UI consistency | 2/5 | A shared Theme and reusable Components exist; visual states, touch targets, safe areas, text scaling, and common device sizes were not verified in Studio. |
| World visuals | 2/5 | Procedural roads/buildings/vehicles and visual-quality options exist; instance counts, lighting review, low-end performance, and LOD behavior are unmeasured. |
| Accessibility | 1/5 | Reduced-motion and visual-quality options exist, but safe-area behavior, 44×44 touch targets, color-independent overlays, and screen-reader behavior are unverified. |
| Security | 3/5 | Server remotes have rate/payload/permission gates, save locks/size checks, and fail-closed name filtering including legacy saves; Studio multiplayer/fuzz tests remain unrun. |
| Documentation | 4/5 | Current release guidance, agent/contributor rules, architecture, skill inventory, remote audit, assets, and release notes are documented; phase history remains partially historical. |
| Release readiness | 1/5 | Rojo source builds, but one-city-per-server model, no slot/menu flow, and missing Studio/DataStore/device/performance evidence block public rollout. |

Studio verification is tracked in `TEST_PLAN.md`; every row currently starts as **Not run**. A proposed non-destructive slot/migration protocol is in `SLOT_MIGRATION_PLAN.md`, and a size-measurement plan is in `SAVE_SIZE_PLAN.md`; neither is evidence of implementation or testing.

## Known issues

### Blockers

- No independent city slots or title/menu flow; one host city is active per server.
- Roblox Studio Play Solo, host/guest multiplayer, API/DataStore round trip, old-save migration, and host-leave failure behavior have not been run here.
- Mobile/tablet layout, safe areas, touch target sizes, and desktop/mobile performance have not been measured.
- Large-city Part counts, server tick time, memory, and frame rate are not measured; no global visual budget or distance LOD is in place.
- StyLua, Selene, and Luau analyzer were unavailable, so formatting/lint/type-check are outstanding.

### Should fix

- Add a repeatable local Luau test runner and broaden tests to cover pathfinding and economy formulas; current opt-in Studio harness covers grid/save logic only and is not run.
- Measure and improve the fixed-size management panels and 28-pixel controls against phone/tablet safe areas and the 44×44 target.
- Add a boot-health summary for optional service failures so unavailable features are clear instead of relying on scattered logs.
- Review verbose economy transaction prints and add a centralized logger if output volume becomes difficult to diagnose.

### Acceptable for this build

- No monetization, analytics, external asset loading, or imported art/audio is present. Keep these disabled until separately reviewed and tested.
- The project label is provisional. Select and clear an original public title and creator-supplied listing art before opening the experience.

## Five Studio checks before any public launch

1. In a separate published test experience, enable API Services and verify new save → build → manual save → server stop → rejoin restores the city; confirm corrupt/unreadable data never gets overwritten.
2. Start a server with two clients; verify guest view-only by default, host opt-in permissions, host-only save/economy actions, and the agreed host-leave save-and-end behavior.
3. Run invalid remote payload cases (NaN/infinity, invalid kinds, oversized/deep tables, out-of-map cells, guest forbidden calls) and confirm no mutation or unhandled server error.
4. Verify new and legacy city/district/transit names are filtered, and that a filtering failure uses safe text or rejects the new name.
5. Test representative phone, tablet, and desktop sizes; then profile small/medium/large cities with MicroProfiler and record instance count, server tick time, client FPS, and memory.



