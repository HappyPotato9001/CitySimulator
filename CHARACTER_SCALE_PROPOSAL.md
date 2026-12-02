# Citizen scale feasibility

## Geometry and rig

At 1dc25fe, default.project.json specifies camera zoom, but contains no explicit avatar rig or avatar size limits. The mode service operates on Humanoid and HumanoidRootPart. No project setting inspected establishes R15-only avatars, a custom HipHeight or a player collision group. Published avatar settings, packages, layered clothing, effective collision envelopes and automatic scaling remain unknown. Use a disposable R15 test dummy with a measured baseline, then a tall/wide R15 and an R6 control.

BuildingVisualFactory:394,475–476 gives width W, leaf width 0.22W and leaf height H=min(2.4,0.35×building height). WALKIN_BUILDINGS_DESIGN uses a nominal 4×7 doorway and a furnished shell width of 8.5 for a 5–6 stud avatar. For uniformly scaled furniture, walls and avatar, geometric upper bound s=min(0.22W/4,H/7,W/8.5). The door is currently a leaf against a solid body, so its dimensions represent a potential opening only. Fixed-thickness replacement walls must be subtracted separately. Assuming H >= 7s, the following are width-limited upper bounds; verify H for each seed/theme. There is no proven engine-supported lower bound.

| Pilot | Levels | W range | Width-limited maximum s across shells | Room-width-only upper bound |
|---|---|---|---|---|
| House | 1–2 | 2.47–3.02 | 0.136–0.166 | 0.291–0.355 |
| Shop | 1–3 | 2.47–3.36 | 0.136–0.185 | 0.291–0.395 |
| Office | 4–5 | 3.34–3.99 | 0.184–0.219 | 0.393–0.469 |

For all three, propose testing 0.12 of baseline dimensions. The common nominal opening is then 0.48×0.84 studs and a scaled furnished shell needs 1.02 studs. A 6-stud avatar would be 0.72 studs tall. These figures reserve clearance for one occupant passing a door. They do not establish that eight occupants can circulate, that accessories fit, or that the physics solver handles the threshold. All three qualify for a future hollow-shell trial if rig and collision tests pass. All three retain instanced entry in this prototype scope.

## Server scale options and hard stop

Prefer R15 Humanoid body scale NumberValues for a private test. Snapshot actual height, width, depth and head scales on the exact character instance once after appearance loads. Multiply those originals together by the same factor independently on each axis, keeping proportions/body type as authored. Observe effective size after the engine updates. Restore originals exactly and discard the snapshot only after successful readback. R6 and missing scales should stay normal with an explanatory message. Do not rebuild joints manually. Applying a modified HumanoidDescription could rebuild appearance and accessories and can race a respawn; restoring a description can also overwrite later appearance changes. Neither approach has a verified minimum scale for this project's avatar settings. Check for clamping by measuring body parts, root size, head, floor clearance and effective bounding box, not just scale values.

Before integrating, prove in Studio that the rig can stand at 0.12, that restore succeeds after a partial application and that a normal-size avatar has clearance at the restore point. The current setMode commits the mode before character setup, and entering a seat can bypass setMode. An untested scale implementation here risks a lodged or permanently mis-sized character. This invokes the explicit Studio and trap hard stops.

## Properties and transitions

| Property | Source location and proposal |
|---|---|
| Walk / jump / hip | GameplayModeService:97–98 sets 16 and 50. Start with speed 1.92. Under fixed gravity scale JumpPower by sqrt(0.12), about 17.32 from 50; when UseJumpPower is false scale JumpHeight by 0.12. Measure automatic HipHeight adjustment before considering an override; never scale it twice. Snapshot original values, including the active jump mode. |
| Camera | default.project.json:20–21 sets zoom 20–400. GameplayModeController:79 binds Humanoid and :94 releases its subject. CameraController:245 handles respawn. Test local Citizen zoom 2.4–48 first, then close third-person zoom against a dummy wall. Use normal occlusion or first person if suitable. Do not assume the near clip plane is writable. Restore actual prior bounds and mode on exit. |
| Doors | GameplayModeConfig:87, InteriorController:29, InteriorService:322 use a 12-stud range. Test 1.44 for a scale-matched door; preserve facing, mode, occupancy, ownership and rate checks. InteriorService:213 gives an instanced exit prompt 6 studs. Keep normal reach in normal-scale rooms. Shared prompts must not be globally retuned per player. |
| Garage and vehicles | PlayableVehicleService:105,253,301,350 sets prompts; :522 and :658 use distance to vehicle center with an extra six studs. Tiny reach against a full-size chassis can be unreachable. Use a genuine reachable door-side point with a tighter server check, and retain the current maximum as an outer bound. Restore before seat:Sit at :568 for cars and aircraft. GameplayModeController:388,519,544 contains multiple boarding calls. Check server entry even when mode did not change. |
| Safe return | PlayableVehicleService:590 currently offsets from vehicle position, including altitude. At normal or tiny scale this cannot guarantee ground. Require validated ground with headroom for the full-size avatar before expansion or re-entry to Citizen. |
| NPCs and streets | CitizenPresentationService:114,130 defines presentation body and head sizes. Compare them to the measured avatar; defer NPC changes. RoadService:226–236 uses 0.22-stud noncolliding curbs. Test actual road surface steps, sidewalk seams and stairs, especially with scaled jump. Keep shared geometry intact. |

One configured ratio applies independently to each eligible Citizen, including late joiners entering from Manager. Use per-character transition generations, capture identity across yielding calls, and roll back a failed apply before accepting a mode change. Restore outside small spaces before any normal-scale instanced room or vehicle transition. Reapply only after a successful return to outdoor Citizen mode. On death or respawn retire the old snapshot, initialize the replacement at normal size, and avoid stale callbacks mutating it. On host leave, disconnect and shutdown clear transient state and restore any surviving character. A restoration failure must end small-character play and use a validated normal-character recovery path.

## Decisions and Studio sequence

1. Approve a disposable R15-only measurement at 0.12 with normal-scale R6 fallback.
2. Decide whether unsupported packages or failed clearance should disable scaled mode for that player. Recommended: yes.
3. Approve testing ground and full-size headroom before expanding, including after an aircraft exit, before enabling real players.
4. If minimum usable scale exceeds 0.136, retain instanced house and shop entry or commission wider door openings; reassess offices independently.

Studio tests, all Not run: (1) baseline with flag off, (2) isolated R15 scale and exact restoration on open ground with forced mid-apply failure, (3) desktop walking, real curb/stair transitions, mock doors and camera clipping, (4) normal-size entry/exit at each pilot's instanced door, (5) garage, car and both aircraft including rejected boarding, (6) two clients and a late joiner, (7) death, respawn, rapid mode switching, host leave and shutdown, (8) repeat on a landscape phone with touch and reduced motion. Block integration if measured geometry, exit, or restoration fails.
