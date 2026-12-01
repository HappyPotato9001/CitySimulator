# Repository guidance

## Project layout

- `src/shared` maps to `ReplicatedStorage.Shared`.
- `src/server` maps to `ServerScriptService.Server`.
- `src/client` maps to `StarterPlayerScripts.Client`.
- `default.project.json` is the Rojo source of truth. Do not edit the generated `CitySimulator.rbxlx` by hand.

## Engineering rules

- Keep money, placement, permissions, saves, and text filtering server-authoritative. Validate every client argument, range, permission, and rate limit at the server boundary.
- Preserve the timed boot path, isolated optional-service initialization, and single `CityHUD` lifecycle.
- Ordinary saves remain lazily at schema v4; only saves containing an active 2×2 pilot tower (`ENABLE_LARGE_BUILDINGS`) write v5. Schema changes must be additive and migrate old blobs; failed loads must never replace existing data with an empty city.
- Keep optional integrations (`ENABLE_ANALYTICS`, `ENABLE_MONETIZATION`, `ENABLE_EXTERNAL_ASSET_LOADING`, `ENABLE_LARGE_BUILDINGS`, `ENABLE_FACADE_STYLES`, `ENABLE_TOWER_INTERIORS`, `ENABLE_HUD_LAYOUT`) default `false` in `src/shared/ReleaseConfig.luau`.
- Route debug telemetry through `src/shared/Log.luau` (`Log.debug`, Studio-gated); avoid hot-loop `print` statements.
- Filter player-authored text with `TextService` before showing or persisting it for others. Fail closed if filtering fails.
- Use original or properly licensed names, art, audio, and models. Never invent asset IDs or use commercial game branding/assets.
- Keep code changes narrow. Separate formatting-only commits from behavior changes. Do not claim Studio/runtime tests unless performed.
- Do not install tools, run downloaded scripts, or make network requests unless the user authorizes them.

## Checks

Run `rojo build default.project.json -o CitySimulator.rbxlx` after each source batch. See `CONTRIBUTING.md` for local formatter/linter/analyzer commands and Studio checks.

