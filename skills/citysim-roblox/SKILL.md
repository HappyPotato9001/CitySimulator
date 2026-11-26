# CitySimulator Roblox project skill

Use this checklist when changing this repository.

## Structure and runtime

- Rojo maps `src/shared` → `ReplicatedStorage.Shared`, `src/server` → `ServerScriptService.Server`, and `src/client` → `StarterPlayerScripts.Client`.
- Keep critical map/remotes startup ahead of optional services. Preserve timed waits, protected optional initialization, and duplicate-HUD prevention.
- Rebuild with `rojo build default.project.json -o CitySimulator.rbxlx` after each source batch.

## Security and persistence

- Treat every RemoteEvent and RemoteFunction payload as untrusted. Check types, finite numbers, bounds, payload size, permissions, and per-player request limits on the server.
- Server owns economy, placement, permissions, and save mutations. Guests are view-only unless the host enables construction; only the host save is persisted.
- Current save schema is v4. Add optional fields and migration defaults; never overwrite a valid save after load/validation failure. Preserve lock and shutdown behavior.
- Use `TextService:FilterStringAsync` and a broadcast-safe filtered result for player-entered names shown to others. Wrap filtering in `pcall`; do not accept unfiltered input when the service fails.

## Product and release

- Use original or licensed content only. Do not add guessed `rbxassetid`/`SoundId` values or third-party game branding.
- Mark Studio-only, multiplayer, DataStore, device, and performance checks as not run until actually performed.
- Test risky save changes in a separate published test experience. Review `PUBLISHING.md` and `PHASE17.md` before release.

## Short checklist

- [ ] Review the relevant source and current docs; trust code over stale phase history.
- [ ] Validate permissions, bounds, failure paths, and text filtering for changed remotes.
- [ ] Add/update a pure-logic test where practical; state whether it ran.
- [ ] Build with Rojo and run `git diff --check`.
- [ ] Record behavior changes, known issues, and Studio-only steps in release notes.

