# Release notes

## Unreleased — quality and policy pass

- Added repository contributor/agent guidance, a CitySimulator-specific skill, a skill/tooling inventory, and an architecture overview.
- Corrected the README's current ownership/save description and identified historical phase notes that require caveats.
- Added a shared `ReleaseConfig.VERSION` value, shown in Settings and recorded additively in save metadata.
- Added fail-closed Roblox text filtering for player-authored city, district, and bus-route names, including names loaded from existing saves. Filtered names are validated before mutation; limits count UTF-8 characters and save validation truncates without splitting Unicode characters.
- Preserved the host-only city rename and existing district-create guest-build permission gate.

## Release status

This project is not approved for public launch. See `PUBLISHING.md` and `PHASE17.md` for blockers and Studio evidence still required. This note does not claim Studio playtesting.

