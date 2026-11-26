# Large-city save-size measurement plan

`tests/StudioSaveSizeHarness.server.luau` implements the Studio-gated synthetic profiles and serialized-size breakdown. It is outside `default.project.json`, creates fresh in-memory save-shaped tables, validates them, and contains no DataStore access or save call. No synthetic profile has yet been run in Studio and no real measurement exists. Do not begin compaction from estimates alone.

## Proposed profiler

- Use the temporary test harness in `tests/`, outside `default.project.json`, hard-gated with `RunService:IsStudio()`. It has no path to `DataStoreService`, `SaveDataService.saveNow`, or live city stores.
- Build a fresh in-memory save-shaped table from `SaveValidator.createEmpty`; add synthetic roads, zones, buildings, utilities, transit, districts, and other large collections using valid bounded structures. Never clone or mutate the active world/save.
- Measure `#HttpService:JSONEncode(payload)` as the serialized JSON byte count. Print the cap, warning threshold, percent used, and counts for every entity group. Keep the estimator's payload shape aligned with `captureBlob()` and validate the generated payload before counting.
- Provide repeatable small/medium/large profiles with fixed seeds. Initial target counts should remain comfortably below configured caps; tune them from actual encoded sizes rather than claiming a measurement before Studio runs.
- Keep synthetic generation disabled in published experiences by both excluding the test file from Rojo mapping and enforcing `RunService:IsStudio()` inside the harness.

## Measurement and compaction gate

1. Generate each profile in memory and capture JSON bytes, count breakdown, cap percentage, and Studio environment.
2. If the large profile is below 75% of 4 MiB, record margin and do not compact. If it is at/above the 87.5% warning threshold, stop and prepare a proposal before changing serialization.
3. Compare candidate approaches on a copy only: cell-run encoding, shorter keys, and fields derivable from other saved state. For each, report measured bytes before/after, percent savings, encoder CPU cost, decode CPU cost, and migration/rollback impact.
4. Wait for user approval before implementing a representation change. Preserve v1–v4 compatibility, keep an old-format reader, and ensure a failed conversion cannot overwrite the last good save.

## Oversize-write safety verification

The existing service refuses payloads at/over the configured per-key cap before the city write and reports a warning near the threshold. The following needs Studio verification in a disposable test experience:

1. Create and successfully save a known-good small test city. Record its summary and raw key value/hash through an authorized test-only inspection path.
2. Use the in-memory size harness to prepare an oversize payload; do not invoke the production DataStore write path with synthetic data.
3. Exercise the size-rejection branch through a test-only injected writer or a focused unit seam that does not use a real DataStore key.
4. Verify the writer callback was never called, the last good stored value is byte-for-byte unchanged, status remains dirty/failed rather than falsely saved, and the player warning is plain language.
5. Remove/disable the test seam in published builds and rerun the Rojo build.

The harness must be copied into ServerScriptService in Studio to run. No measured small/medium/large result exists yet; all are **Not run**. Results belong in `TEST_PLAN.md`.

