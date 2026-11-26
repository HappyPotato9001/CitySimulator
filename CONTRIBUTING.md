# Contributing

## Local checks

Run from the repository root in PowerShell:

```powershell
rojo build default.project.json -o CitySimulator.rbxlx
git diff --check
stylua --check src
selene src
Get-ChildItem src -Recurse -Filter *.luau | ForEach-Object { luau-analyze $_.FullName }
```

Only Rojo and Git checks are currently available in the supplied environment. StyLua, Selene, and Luau analysis commands are documented for use after the user approves installing trusted versions. Exact official release versions, digests, and proposed repo-local install commands are recorded in [TOOLING_LOOKUP.md](TOOLING_LOOKUP.md); do not install or download tools without that approval. Wally is unnecessary until the project has actual package dependencies.

`src/shared/ReleaseConfig.luau` sets analytics, monetization, and external-asset integration flags to `false`. Those integrations are not present in the current source; each future integration must read its flag at the activation boundary before it is considered gated.

## Tool sources

Use only the official projects: [Rojo](https://github.com/rojo-rbx/rojo), [StyLua](https://github.com/JohnnyMorganz/StyLua), [Selene](https://github.com/Kampfkarren/selene), and [Luau](https://github.com/luau-lang/luau). Pin versions and review official install instructions before installation; this repository does not silently bootstrap binaries or run installer scripts.

## Studio review

Connect Studio's Rojo plugin to `rojo serve`, then use Play Solo and Start Server with multiple clients. Studio playtests, DataStore tests, device emulation, and MicroProfiler checks are separate from a successful Rojo build and must be reported independently.

The opt-in pure-logic harness is `tests/StudioSelfTests.server.luau`. It is outside the Rojo project mapping; copy it to `ServerScriptService` in a disposable Studio session, run it once, then remove it. It covers grid math and save migration/JSON validation. It does not cover live pathfinding/economy services.

The step-by-step Studio matrix and results ledger are in [TEST_PLAN.md](TEST_PLAN.md). Slot migration design is documented in [SLOT_MIGRATION_PLAN.md](SLOT_MIGRATION_PLAN.md); it is not implemented yet. Large-city size measurement is planned in [SAVE_SIZE_PLAN.md](SAVE_SIZE_PLAN.md).

## UI review checklist

- Check hierarchy, contrast, text truncation, and consistent spacing/type/radius/stroke tokens.
- Verify hover, pressed, disabled, and error states.
- Check 44×44-pixel touch targets, safe areas, text scaling, and overflow at phone, tablet, and desktop sizes.
- Check reduced motion, color distinction without hue alone, and that no effect flashes.
- Verify all visible buttons work and all player-facing errors use plain language.

