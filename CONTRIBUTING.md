# Contributing

## Local checks

Run from the repository root in PowerShell (approved repo-local binaries live under `.tools/`):

```powershell
rojo build default.project.json -o CitySimulator.rbxlx
git diff --check
.tools/stylua.exe --check src tests
.tools/selene.exe src
Get-ChildItem tests/*.test.luau | ForEach-Object { .tools/lune.exe run $_.FullName }
```

The repo-local `.tools/` directory holds checksum-verified official binaries (`stylua.exe`, `selene.exe`, `luau-analyze.exe`, `lune.exe`, plus `roblox.yml`) recorded in [TOOLING_LOOKUP.md](TOOLING_LOOKUP.md). Standalone `luau-analyze` validates pure-logic shared modules and tests (Roblox runtime globals remain unresolved without type definitions). Never install unapproved binaries or run downloaded scripts.

`src/shared/ReleaseConfig.luau` sets all optional rollout flags (`ENABLE_ANALYTICS`, `ENABLE_MONETIZATION`, `ENABLE_EXTERNAL_ASSET_LOADING`, `ENABLE_LARGE_BUILDINGS`, `ENABLE_FACADE_STYLES`, `ENABLE_TOWER_INTERIORS`, `ENABLE_HUD_LAYOUT`) to `false`. New or risky integrations must check their flag at the activation boundary. Use `src/shared/Log.luau` for Studio-gated debug logs (`Log.debug`) instead of hot-loop `print` calls.

## Tool sources

Use only the official projects: [Rojo](https://github.com/rojo-rbx/rojo), [StyLua](https://github.com/JohnnyMorganz/StyLua), [Selene](https://github.com/Kampfkarren/selene), and [Luau](https://github.com/luau-lang/luau). Pin versions and review official install instructions before installation; this repository does not silently bootstrap binaries or run installer scripts.

## Studio review

Connect Studio's Rojo plugin to `rojo serve`, then use Play Solo and Start Server with multiple clients. Studio playtests, DataStore tests, device emulation, and MicroProfiler checks are separate from a successful Rojo build and must be reported independently.

The opt-in pure-logic harness is `tests/StudioSelfTests.server.luau` (and `src/server/Services/StudioPerfHarness.luau` runs automatically only when `RunService:IsStudio()`, never mutating saves). Copy `tests/StudioSelfTests.server.luau` or `tests/StudioSaveSizeHarness.server.luau` to `ServerScriptService` in a disposable Studio session when testing grid/save/payload behavior. Pure Lune unit suites under `tests/*.test.luau` run locally via `.tools/lune.exe`.

The step-by-step Studio matrix and results ledger are in [TEST_PLAN.md](TEST_PLAN.md) and [release/LISTING.md](release/LISTING.md). Slot storage/migration is documented in [SLOT_MIGRATION_PLAN.md](SLOT_MIGRATION_PLAN.md); large-city measurement and compaction thresholds are in [SAVE_SIZE_PLAN.md](SAVE_SIZE_PLAN.md).

## UI review checklist

- Check hierarchy, contrast, text truncation, and consistent spacing/type/radius/stroke tokens.
- Verify hover, pressed, disabled, and error states.
- Check 44×44-pixel touch targets, safe areas, text scaling, and overflow at phone, tablet, and desktop sizes.
- Check reduced motion, color distinction without hue alone, and that no effect flashes.
- Verify all visible buttons work and all player-facing errors use plain language.

