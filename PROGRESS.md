# Release candidate work log

### Stage 0: Orient

- [x] 0.1 Report branch, git status, stashes, which commits exist for slots/migration/title menu.
- [x] 0.2 Create a working branch from the committed slot work (never from an unreviewed stash). Confirm the base in two lines.

### Stage 1: Land slots and migration (stash: `slot-migration-pending-review-delete-race` on `codex/slot-migration-pending-review`; apply selectively, hunk by hunk)

- [ ] 1.1 Keep only: lease retention after failed host-leave save, read-only slot selection after host leave, index read-back verification, lease token check, duplicate RequestSaveStatus binding removal, slot 1 migration tombstone.

- [ ] 1.2 Delete = verified backup (unique key per attempt, never overwritten with older data), then UpdateAsync with a pure non-yielding transform that returns nil unless the slot still matches the verified backup; slot becomes a tombstone (backup key, checksum, deletedAt, version). Changed since backup: new backup, retry once. Lease holder only. Resumable at every step. No purge; keep backups at least 30 days. Restore is conditional, only into a slot holding the matching tombstone. Deleting slot 1 never re-triggers migration. No GetAsync then Set/Remove on the same key.

- [ ] 1.3 Migration order: read legacy key once, normalize, checksum; write staging copy (deterministic key from slot, copyId, checksum); verify; index "copying" with copyId/staging key/checksum; write markerless slot copy FROM STAGING and verify; conditionally add marker {migration={sourceKey,sourceSchemaVersion,copyId}} via UpdateAsync and verify; index "complete"; then conditionally remove staging. Retry resumes from verified staging and never rereads legacy; missing/corrupt staging fails closed; a markerless slot is completed only if its checksum matches the recorded value, otherwise conflict (never overwrite). Slot 1 cannot load or autosave while "copying" (menu: "Finishing your city upgrade"). Legacy key never modified or deleted. copyId deterministic. Marker survives autosave. Orphaned staging keys never auto-deleted.

- [ ] 1.4 Fix the marker order in the already-committed migration code in a NEW commit; state whether marked-but-unverified data could exist in a real DataStore and give a manual cleanup procedure (no auto-repair).

- [ ] 1.5 Tests with an interleaving mock DataStore: every crash point for delete and migration, corrupt staging, legacy changing mid-migration, failed cleanup, double run, corrupt legacy never marked, v1-v4 sources, failed load never writes, slot 2 not writable while slot 1 active, lease expiry mid-delete.

- [ ] 1.6 Update TEST_PLAN.md (new cases "Not run"), SLOT_MIGRATION_PLAN.md, PUBLISHING.md runbook (conflict state, orphaned staging, manual restore), QUALITY_SCORECARD.md. Keep PHASE18_PROPOSAL.md in its own docs commit.

### Stage 2: Tooling (install approved for exactly the four tools)

- [ ] 2.1 Confirm `gh --version` and login.
- [ ] 2.2 For each archive: download, verify SHA-256 from TOOLING_LOOKUP.md (mismatch = delete and stop), `tar -tf` listing (stop if unexpected contents), extract to repo-local `.tools/`. No PATH/registry changes.
- [ ] 2.3 Add `.tools/` to .gitignore (not the lock file); commit `.tools/tools.lock.md` and `scripts/install-tools.ps1`.
- [ ] 2.4 Run `stylua --check`, then a formatting-only commit.
- [ ] 2.5 `selene src` (stdlib download = hard stop).
- [ ] 2.6 `luau-analyze` on shared, server, client.
- [ ] 2.7 Lune on pure-logic tests; isolate Roblox-API tests as Studio-only. Report bugs separately from style fixes.

### Stage 3: Tower pilot and v5 saves (new branch from the Stage 1 result)

- [ ] 3.1 Check how Phases 13/14 added optional v4 fields; confirm whether a bump is truly needed (if an allowlist fix would preserve the field AND old code would not strip it, hard stop and ask).

- [ ] 3.2 Large buildings behind ReleaseConfig flag, default OFF. One 2x2 `office_tower_2x2`, direct placement on Commercial-zoned cells with road frontage along the perimeter. Reserve footprint cells so zoned growth cannot spawn 1x1 buildings there; demolish refunds and returns cells to Commercial.

- [ ] 3.3 Save: v5 written ONLY if the save contains a large building (lazy bump); additive optional field storing anchor cell, template id, rotation. Confirm the old v4 loader REJECTS v5 (fails closed); if not, add a rejection path and flag it. Flag OFF + v5 save with towers: preserve data out of the live world or refuse with a plain message; never delete, flatten, or autosave without them.

- [ ] 3.4 Reuse existing commercial job/occupancy data only. Undo/redo cleanly disabled for large buildings. Procedural visuals: podium, tower, setbacks, signage, rooftop details, lit windows, stable seeds, within part budgets.

- [ ] 3.5 Tests: placement, overlap, rotation, frontage, demolish refund balance, v1-v5 load, v5 round trip, flag-OFF preservation, v4 loader rejecting v5, lazy bump, corrupt v5 never written. Runbook note: rollback after any v5 save needs the pre-v5 slot backup; back up before enabling the flag in the test experience.

### Stage 4: Entering buildings (characters walk into buildings)

- [ ] 4.1 Audit the current enter/exit path (prompt placement, teleport, camera, controls, failsafes, remote validation) and record it.
- [ ] 4.2 Reliable entry via ProximityPrompt, F key, and a 44x44 px touch button near the door; exit via exit pad, always-visible Exit button, and key.
- [ ] 4.3 Server validation on every entry/exit remote: type, range, NaN/inf, building exists and enterable, distance to door, not already inside, per-player rate limit.
- [ ] 4.4 Never trap a player: return to the exterior door on error, cleanup, mode change, respawn/death, disconnect; failed entry leaves the player outside with a plain message.
- [ ] 4.5 Deterministic interiors from building seed and type (residential, shop, office; tower lobby with elevator to instanced floors) with bounded part counts.
- [ ] 4.6 Hard caps: 3 active interiors per server, 8 occupants each, lower on Low tier; cap hit = "too busy," stay outside; clean up when empty.
- [ ] 4.7 Real data only in interiors (jobs, filled jobs, open/closed, occupancy).
- [ ] 4.8 Multiplayer: demolish while occupied evacuates first; host leave evacuates then shows guests a session-end screen ("The host left. Their city was saved" or "could not be saved") with Return to Menu; shutdown evacuates; saves write no interior state.
- [ ] 4.9 Interior HUD (name, floor, Exit) using Theme tokens; Studio-only debug counters.
- [ ] 4.10 Tests + TEST_PLAN.md cases (all "Not run").

### Stage 5: Mobile and performance

- [ ] 5.1 Audit instance budgets, hot loops, replication, leaks, quality tiers.
- [ ] 5.2 Distance culling/LOD for window glow, furniture, props, pedestrians; dirty flags instead of all-city loops; pooling and per-tier caps; leak fixes; each optimization its own commit with an estimated saving.
- [ ] 5.3 Defaults: new mobile players start on Low or Medium; setting persists.
- [ ] 5.4 Touch: every tool/panel/mode usable by touch, 44x44 px targets, safe areas, UIScale, pinch zoom, two-finger pan, tap-to-place confirm/cancel, tap alternatives to hover tooltips; gamepad working or clearly marked unsupported.
- [ ] 5.5 Studio-only counters and an in-memory synthetic city generator (small/medium/large, never saved).
- [ ] 5.6 Write an exact MicroProfiler procedure and results table (all "Not run").

### Stage 6: First 10 minutes

- [ ] 6.1 Walkthrough audit with estimated seconds per milestone from real config.
- [ ] 6.2 State-verified tutorial (advances only on real world state), skippable and replayable.
- [ ] 6.3 Tune starting funds/early costs/spawn delay/early demand so the first building appears in about 60-90 seconds; list every changed value (old, new, reason).
- [ ] 6.4 "What should I do next?" hint from real demand factors with a jump-to button.
- [ ] 6.5 Plain-language rejection messages with a marker on the blocking cell.
- [ ] 6.6 Broke-with-no-income recovery using existing systems only; one-time, non-exploitable (new money source = hard stop).
- [ ] 6.7 Placement ghost valid/invalid, build-in effect, milestone toasts, SoundManager slots (empty, silent-safe), volume sliders.
- [ ] 6.8 Gentle or off early disasters; keep goals visible.
- [ ] 6.9 Write an observer sheet for watching a new player.

### Stage 7: More building types, model remake, original CS2-style UI (all flags default OFF)

- [ ] 7.1 Audit catalog and how buildings are stored; answer whether older code would keep, reject, or drop a new def id and whether autosave would erase it. Use the safest approach consistent with Stage 3 (lazy bump or preserved placeholder); a new save-format decision = hard stop.

- [ ] 7.2 Modular Part kit (podium, shaft, facade bays, window rhythm, balconies, cornices, setbacks, roofs, rooftop equipment, signage, entrances) deterministic from seed/def/level/theme/facing; per-building Part budgets; Low/Medium/High reduce detail; far buildings simplified; existing attributes preserved; visuals never change simulation or saves.

- [ ] 7.3 Remake existing categories first, then add types using ONLY existing systems (jobs, housing, utilities, services, land value, upkeep), all values in config; exclude anything needing a new system (e.g. hotels without an occupancy model). Balance table; no exploits or dead choices. Single-cell footprints unless I approve more.

- [ ] 7.4 Original UI built on Theme.luau/Components.luau tokens: top bar, bottom category toolbar with expandable tool tray and tooltips, left info-views menu with legends, tabbed inspect panel, budget/economy/policy windows, event feed, status widget. Real data only. Original icon set from Frames/glyphs; empty image slots. Reduced motion honored; ReleaseConfig flag to switch old/new HUD. Write UI_STYLE_GUIDE.md.

- [ ] 7.5 Tests: seed determinism, part budgets, def validation, unlock and placement rules, save round trip, old-save load, flag-OFF preservation.

### Stage 8: Release hygiene (feature freeze from here)

- [ ] 8.1 Remove or gate debug code with RunService:IsStudio(); add a Log module with levels; remove per-tick prints, dead code, LegacyToolHosts if unused.
- [ ] 8.2 Remote audit table (type, range, NaN/inf, bounds, permission, rate limit) for every remote; confirm the client can never set money, prices, population, or saves; server caps on Parts, vehicles, pedestrians, mega-projects.
- [ ] 8.3 TextService filtering for all player-typed text shown to others, with pcall and safe fallback.
- [ ] 8.4 DataStore: versioned keys, retry with backoff, budget checks, size warning before 4 MB (rejected oversize writes never replace the last good save), BindToClose in time, graceful shutdown message.
- [ ] 8.5 Studio-gated synthetic save-size measurement with per-section breakdown; propose compaction ONLY if large exceeds about 50% of 4 MB, and do not implement it.
- [ ] 8.6 AnalyticsService events (no personal data): tutorial completion, first road/zone/building, first 100 pop, session length, save success/fail, errors, version tag.
- [ ] 8.7 ReleaseConfig kill-switches for every risky feature, safest default.
- [ ] 8.8 Confirm VERSION is shown in Settings/Credits and in save metadata.

### Stage 9: Docs and final report

- [ ] 9.1 Update README.md (accurate phase list), CONTRIBUTING.md, AGENTS.md, SKILLS_LOG.md, ASSETS_NEEDED.md, PUBLISHING.md (Creator Dashboard checklist, maturity questionnaire notes, test-experience-first rollout, emergency runbook), RELEASE_NOTES.md (v1.1 ideas listed, not built), TEST_PLAN.md, QUALITY_SCORECARD.md. Store-page copy, icon/thumbnail art briefs, trailer storyboard (no fake asset IDs).

- [ ] 9.2 Release test matrix (test, platform, expected, Passed/Failed/Not run).

- [ ] 9.3 FINAL REPORT: PROGRESS.md summary (Done / BLOCKED / hard stops), commit list, all pasted tool output, Known Issues (blocker / should-fix / acceptable), 1-5 scorecard with justification, Go/No-Go with the top 5 risks, a first-24-hours watch list, and the exact steps I must run by hand in Studio, in this order: slot and migration tests, tower save/load with flag on/off, entering buildings (desktop, mobile emulator, two clients), DataStore outage, real phone, MicroProfiler captures at three city sizes, watching one real new player. Do not recommend public launch until I mark those Passed.

## Observed results


### 0.1 Repository at intake

Branch was codex/phase18-multicell-ui at 3e09aa3. The worktree already contained changes to 40 tracked files and 15 untracked entries (including the release directory). Git reported one stash, slot-migration-pending-review-delete-race, based on bf49803. The stash was left intact. The title menu and slots landed in 39b2193. Lease hardening, deletion, marker ordering, interleaving tests and the runbook landed in f72b63e, 2cb58b2, 300e743, a86c012 and 94c4fd0 respectively.

Observed Rojo output:

    Building project 'CitySimulator'
    Built project to CitySimulator.rbxlx

### 0.2 Branch base

Created codex/release-candidate-verified at 3e09aa3, the existing descendant of 94c4fd0 and 64cc764.
The later v5 validator was already committed. Existing worktree edits carried forward. No stash was applied.
