# Walk-in building pilot

## Scale decision

GRID_SIZE is 4 studs. BuildingVisualFactory builds a solid body whose width and depth equal four times the level scale times seed jitter (0.95–1.05). Residential and commercial use the same dimensions. Offices are commercial levels 4–5. The house and shop are ordinary zoned families, not separate saved definitions. The existing 2×2 tower is a separate pilot and excluded.

| Level | Width and depth, studs | Base height before theme and seed | Existing facade budget Low / Medium / High |
|---|---|---|---|
| 1 | 2.47–2.73 | 5 | 12 / 18 / 18 |
| 2 | 2.74–3.02 | 9 | 14 / 24 / 24 |
| 3 | 3.04–3.36 | 14 | 20 / 46 / 46 |
| 4 | 3.34–3.70 | 20 | 28 / 78 / 78 |
| 5 | 3.61–3.99 | 28 | 34 / 118 / 118 |

The current door width is 22% of the body, roughly 0.54–0.88 studs. For design, reserve a 4×7 stud clear doorway and an 8×8 stud clear room, allowing a roughly 5–6 stud tall character, furniture and a clear return route. These are design allowances, not measured avatar limits. With 0.25-stud walls the minimum shell is 8.5×8.5, requiring at least 3×3 four-stud cells even before setbacks. Increasing height cannot solve the floor area. No new footprint is authorized. All three retain existing rooms. PROGRESS_F.md contains the committed coverage matrix for zoned, civic, attraction and project models. Whole-model counts vary by frontage, level, theme and seed; runtime counts are unmeasured. BUILDING_VARIANTS.md distinguishes facade limits from additive architecture-kit counts.

## Exterior and entry

House: timber-framed entry and recessed dark glazing. Shop: painted street-facing surround and glazed front door. Office: brushed-metal surround with cool glazing. Reuse existing frame, leaf and existing prompt anchor. Use road-facing axes and existing size calculation, with no new instances or collision changes. Added exterior and interior Parts for every pilot and level: 0 at every tier. Leave existing window lighting, theme, roofs, seed variations and far LOD in place.

## Deferred room design

For a future approved footprint, ground level would have one residential living room, shop sales floor, office reception, industrial visitor lobby, civic reception or attraction foyer. Upper levels remain visual massing. Reserve the street axis as a clear corridor and align window bays with room walls. Cap furniture at three items near walls, with one on Low and no ambient NPCs. Use material swaps for night windows. Use real occupancy, filled jobs or operational status from existing services. Avoid per-window lights.

Proposed server proximity interval 0.5 seconds, radius 16 studs, empty-room teardown after 10 seconds. Reserve one of three rooms atomically (one on Low), cap occupants at eight (four on Low), and leave excess visitors outside with a busy message and manual retry. Nearby visitors share the reservation. Construct an anchored floor and segmented walls before enabling entry; build at most four furniture/shell Parts per frame. A future 24-Part room would take six slices, plus scheduling latency. Keep an outward escape route independent of an animated leaf and use immediate motion for reduced-motion players. Reject incomplete builds, release reservations, and destroy all temporary objects and listeners. No active in-place rooms, queue or counters are warranted for the three current shells.

Trap checks for any future pilot: door blocked or build failed, keep visitor outside; floor absent, disable entry; demolition or replacement, evacuate before destruction; respawn or death, clear occupancy and restore ground position on character readiness; mode change or host shutdown, evacuate before teardown; disconnect, release immediately; concurrent exit, make cleanup idempotent. Record no room or occupant state during save. Actual avatar bounds, exterior collision, touch reach, gamepad, eviction and frame rates require Studio. All Not run.
