# City Foundry passenger rail proposal

## 1. Choose a scale a Citizen can actually board

The code has buses and bus routes, not a rail graph. TransitService:411–475 estimates boardings each tick; those figures are not individual passengers waiting for a train. PHASE16's vehicle-kit description does not imply player-accessible AI cars. VehicleVisualKit's anchored Car is 2.1×1.15×4.2 studs and its Bus is 2.6×2.2×8.5 (width, height, length). A cell is 4 studs. RoadService:100 multiplies 3.6 by the catalog width scale (0.55–1.7 gives 1.98–6.12 studs). Half of an ordinary two-way 3.6-stud road is 1.8 studs; traffic follows offsets of ±0.55, not the center of a real-scale traffic lane. Roblox avatar dimensions vary. The walk-in design uses a 5–6 stud tall character and allows a 4×7 doorway; the 12% probe is not evidence of working small-character locomotion.

Recommend a wider corridor with normal-size Citizens. A one-cell train scaled to match the bus cannot contain the proposed door plus wall posts. Reserve three cells (12 studs) per single track on straights. Use an 8-wide, 24-long electric power car, 4-stud rail gauge, 7.5 clear headroom, 4×7 clear door, 2-stud-high platform flush with the floor. Two 0.25 walls leave 7.5 inside; two 1.5-deep seat banks leave a 4.5 aisle. Allocate six studs of car length to the cab and reserve a 4-wide path to the side door. Standing fits on paper in both compartments. Camera, accessories and safe boarding need Studio. Use floor-defined boarding points and seated anchors in motion for the pilot.

## 2. Track and placement

Use a separate server graph keyed by grid coordinates and orientation. Borrow GridUtil conversion, RoadNetworkService adjacency invalidation and PlacementRules rejection patterns. Never insert track edges into road A*. Preview cells and clearance on the client; recompute the entire reservation on the server, including station approaches and platform exits. Reject roads, buildings, utilities, zoning, project reservations, steep terrain and map-edge overflow. Reserve the clearance against subsequent placement too. No terrain flattening, pollution, noise or land-value modifiers.

Pilot on flat ground with straights and tangent quarter-circle curves of radius at least 32 studs. Check swept corners and car overhang along every curve rather than assuming three cells always suffice. No diagonal freehand segments. Validate continuous tangents at joins. Support terminus reversal using a cab at each end; reserve full stopping distance before a dead end. Later permit closed loops and one diverging switch with a locked route. Elevated road metadata alone doesn't prove enough headroom for rail. Bridges require measured vertical separation and safe escape access. Tunnels, grades and at-grade road intersections are deferred.

## 3. Stations

The pilot halt is an island-free side platform, 5×14 cells (20×56 studs) including one track. Two 24-stud cars plus a 1-stud coupling gap occupy 49 studs, leaving 7 for stop tolerance. Reserve an unobstructed ramp and street-side exit beyond that rectangle if needed. Check level ground, straight aligned track, road/sidewalk access, and full door alignment. A bus stop near the entrance is a walking transfer, not permission to reuse bus rider counts. Model a platform edge stripe, canopy posts outside the clear path, line-color fascia, seat, sheltered ticket area and station-name board. Use generated names in the pilot. A through station would duplicate platforms and tracks with protected street access; a terminal adds a buffer, turnback block and end concourse. Yard/depot tools wait until stock assignment is needed.

No simulated jobs, happiness, accessibility, land-value boost or operating charge in the pilot. Future accessibility would need one shared catchment calculation, including transfers, to avoid double-counting. New fares, costs, refunds and upkeep are approval decisions.

## 4. Train appearance and budgets

Original double-ended electric design: sloped cab windscreen, recessed destination panel, contrasting door surrounds, alternating window pillars, dark underframe, two bogies and a recessed coupler. Passenger cars repeat window spacing; open doorways line up with the aisle. Seed line colors from a stable line ID and use one district accent on station signs. Use steady headlights, red tail markers and interior material swaps. Build a simple roof pantograph silhouette at High. No freight, smoke effects, external models or simulated overhead wiring.

| Proposed hard Part ceiling | Low | Medium | High | Far |
| --- | ---: | ---: | ---: | ---: |
| Power car with cab and passenger area | 28 | 46 | 64 | 5 |
| Trailer including coupling | 22 | 36 | 52 | 4 |
| Two-car train | 50 | 82 | 116 | 9 |
| Small halt | 24 | 42 | 60 | 8 |
| Later through station / terminal | 40 / 48 | 72 / 84 | 100 / 120 | 14 / 16 |

These are design ceilings, not measured counts. Count all BaseParts including floors, prompts' parent parts and boarding anchors. Share one window strip per side at Low, omit handrail uprights and separate wheel faces at distance. Passengers keep near geometry. Server owns invariant collision proxies; client LOD cannot remove a safety surface. Prefer simple silhouettes over detailed curved glass, working suspension or complex joints. Limit pilot to two trains, two cars each (one train on Low private test), independent of the 80-road-vehicle cap. Prototype the actual worst-case station and car budgets before committing art across types.

## 5. Movement and signaling

Integrate speed and distance on the server using bounded substeps. Propose 16 studs/s cruise, 4 studs/s² acceleration and 8 studs/s² service brake. At cruise, braking distance v²/(2b) is 16 studs. Add reaction distance for one control interval, a 4-stud margin, and train length before releasing a block. Precompute sampled arc length for curves. Sample both bogie centers at offsets along the same route history for each car; orient from the chord, including across switches. Do not chain cars with unconstrained physics. Replicate authoritative route revision, position, speed and time using server-owned attributes; clients interpolate cosmetics and snap on route revision.

Give exclusive authority over the whole single-track section and receiving berth before departure. Release the section only after the tail clears. For junctions, reserve the complete conflict set atomically in canonical order and lock switch position. Never enter on a failed reservation. Oldest waiting train wins ties. For an invalid cycle, cancel only unentered reservations and recompute once; if still blocked, hold and display “Service held” until a route or occupancy change. Never release a physically occupied block on timeout.

## 6. Three operating modes and proposed network contract

Automatic shuttle reverses between two halts, dwells 6 seconds, closes doors, verifies the boarding zone is clear, then requests its next block. Scheduled operation adds ordered stops, train count, dwell and headway. Use city simulation time for timetables; pause freezes departures. A late train gets a new feasible departure, without racing to catch up. Example: A–B–C every 90 simulation seconds, two assigned trains, six seconds dwell. Reject assignments inconsistent with the track or available berths.

A Citizen boards only when docked on the correct platform with doors open. Up to four passengers per car and one driver per train, proposed. A separate cab prompt requests control while stopped. Server atomically exchanges automatic authority for one live driver lease. No client network ownership of the train. Positive throttle requests traction; brake dominates. Speed limits, red signals, remaining stopping distance and door interlocks always override input. Stop assist targets the marked berth. On lost input for one second, cut traction and brake. On disconnect or mode change, release the lease, hold safely, then return dispatch to automatic. Other riders see the same authoritative lights, stops and doors. Emergency exit remains available regardless of control authority.

Existing EnterVehicle takes a bounded string but resolves a model in PlayableVehicleService's registry and assumes seats/one driver. Existing ExitVehicle targets caller occupancy. Reuse the requests only by explicit server routing to rail occupancy; preserve car validation. AircraftInput's five flight axes and aircraft-only guard cannot safely represent rail doors, horn or driver authority. Prefer server-side station/cab ProximityPrompt callbacks with independent distance, rig, dwell, permission, cooldown and lease checks. Proposed new event TrainControl(sequence:int 0..2147483647, throttle:number 0..1, brake:number 0..1, doors:boolean, lights:boolean, horn:boolean). Require exactly six finite correctly typed arguments, increasing sequence within the current cab session, verified caller/seat/train lease; rate limit 12/s, burst 4, horn once per 2s. Commands are desired states, not positions. Reject door opening outside a berth or while moving. Consume only the latest valid command.

Later host construction/scheduling needs an approved RPC or a deliberately versioned existing construction contract. Proposed TrainEdit(action, payload) with tagged exact payloads: placeSegment {x,z,heading,shape}, placeHalt {x,z,heading}, remove {x,z}, setLine {lineId,stationIds,count,dwellSeconds,headwaySeconds}. Integers in grid bounds, cardinal headings, catalog-only shapes, 2–16 distinct connected stops, count 1–2, dwell 3–30, headway 30–600. Server checks ready host session, rate limit 3/s burst 3, full occupancy, current graph revision and costs before any mutation. For stale edits add expectedRevision as a required integer argument. Return ok, message and authoritative revision. Approve both contracts separately. Fixed-route pilot needs no edit RPC.

## 7. Ridership and finance

TransitService:444–457 estimates bus ridership and conditionally applies TrafficConfig.TICKET_REVENUE_PER_PASSENGER (0.08). Existing stop maintenance is 4 per tick, route operating cost 18 and assigned bus cost 6. Bus stop and route creation cost 2500 and 1500. None is automatically a rail rate. Show actual boarded players separately from estimated bus passengers. For pilot use a prebuilt free shuttle with zero financial effect, no construction/refund interface and silent horn. Any attribution of simulated riders or treasury charge needs an approved migration of demand allocation and balance tests.

## 8. Crossings

Reject level crossings in the pilot. Later reserve a crossing before granting a rail signal. Hold approaching road AI upstream, reserve a downstream exit cell, and drain vehicles and pedestrians already in the crossing. Emergency vehicles also wait; never reroute dispatch through rail blocks. Use noncolliding gates, steady stop lights and text/shape indicators. The player can always walk out. If the crossing remains occupied, the train stops. No pushing, lethal hitbox or timer that forces the train through. Road statistics can change from waiting; require explicit equivalence testing or approval before enabling.

## 9. Persistence decision

SaveValidator:160–171 rejects unsupported schema versions. Lines 239–241 select v4 or tower v5. Lines 582–621 rebuild known zoned fields and explicitly attach validated largeBuilding data; an extra definition ID in an otherwise ordinary record is lost, an invalid zone can skip the row, and an unknown tower template fails validation. Lines 255 and 977 work on and return the migrated blob, so claiming all unknown top-level fields are immediately stripped is inaccurate. SaveDataService:362 exports known live city state and selects the schema again. Unknown rail fields cannot rely on survival through a load/save cycle. No rail belongs in the zoned building list.

| Option | Flag off / older writer | Recommendation |
| --- | --- | --- |
| Lazy next schema | New reader refuses rail city before world initialization with all writes gated. Verified older reader refuses newer schema. | Preferred for authored rail |
| Same-version inert placeholders | New reader must preserve bytes and reserve cells. Older writer can ignore and erase them. | Unsafe alone |
| Lazy version plus placeholders | Old builds refuse; new builds can display inert reservations but must merge every write and respect overlaps. | Defer complexity |

Fixed pilot needs no persisted rail data. For authored networks propose optional rail={segments:[{x,z,heading,shape,elevation}],stations:[{anchorX,anchorZ,heading,kind}],lines:[{id,stopAnchors,trainCount,dwellSeconds,headwaySeconds}]}. Station identity is its unique anchor. All route positions, motion, switch leases, drivers, passengers and train instances are transient. At this base the next schema would be v6; coordinate with the separate building-type proposal before allocation. Validate all rail bytes and references before any normalizer can skip invalid records. Reject duplicates, malformed or unknown types and version mismatch; suppress manual/automatic/exit/shutdown writes after rejection. Combined tower+rail needs both flags. Only explicit valid removal of all authored rail permits downgrade. Keep a pre-rail backup and retain current rail save on rollback. No slot, migration, lease or key changes.

## 10. Interface and lifecycle

Transit dock: Track, Halt, Line editor; depot only if implemented. Show footprint, connection/grade requirements and approved cost; highlight conflicting cells before submit. The line editor shows ordered stops, service interval, dwell and assigned fleet, plus validation against connected track. A cheap schematic is enough. Driving HUD within existing mode UI shows speed/limit, next stop, signal text and shape, throttle, brake, doors, stop assist, Exit and separate Stop. Controls minimum 44×44 with landscape safe insets and a reduced-motion camera. Gamepad driving marked unsupported until verified; always expose a focusable Exit. No second CityHUD.

Server tracks a passenger manifest per train and exactly one cab lease. Keep prevalidated ground escape points at each station and a fallback at city spawn with headroom. Emergency exit from any segment uses an available safe point, including for a moving train. Abort service launch if no safe destination. Demolition first closes boarding, revokes authority, stops movement, evacuates all occupants and confirms releases before removing geometry. Death/respawn clears old-character membership and restores the new character at ground level; disconnect releases immediately. On host leave or shutdown, evacuate before city teardown while characters exist. All cleanup idempotent; on errors hold service and use the same escape routine. No collision damage. No external audio dependencies: empty slots for motor, horn, brake, crossing bell and announcements.

## 11. Verification and pilot sequence

Pure tests: tangent/arc-length continuity, reverse travel and car spacing; stopping envelope under jitter; switch locks, tail release, deadlock breaker upper bound; paused/late timetables; seed palette determinism, budget/cap arithmetic and flag-off parity. Save fixtures: v1–v5 no rail unchanged; valid rail round trip; mixed tower and rail; unknown, corrupt and flag-off refusal with zero writes; older loader rejects new version; rollback backup restored only with explicit authorization. Compare economy and AI trip/congestion outputs on identical fixed inputs. Studio counters for live trains/cars, BaseParts by tier, passengers, held blocks, crossing waits, build time and frame time. Unverified until measured.

Studio order, all Not run: flag-off comparison; flag-on track and station footprint checks when authored rail exists; automatic straight/curve shuttle; Citizen boarding and assisted cab driving; both handoffs and stale input; crossing drain/hold in later phase; two clients contending for cab, rider exit, disconnect, respawn, demolition and host leave; Low tier; landscape phone touch; then desktop/mobile frame captures with two trains and 80 AI vehicles. Targets 60 and 30+ FPS respectively.

## Decisions before implementation

1. Approve normal-size avatars, a three-cell straight corridor and swept clearance on curves.
2. Approve a fixed private shuttle first: two halts, one double-ended power car, one straight and one curve, automatic then player-driven. Defer schedules, editable tracks, switches, crossings, freight and depot until boarding, safe exits and performance pass.
3. Approve fare-free operation without rail upkeep, simulated passengers, refunds or treasury effects for this pilot.
4. Approve the proposed driver event and rail routing of existing boarding/exit requests; defer host editing RPC until needed.
5. Approve no pilot persistence. For later authored networks decide the lazy schema allocation jointly with new building types.
6. Approve safe-ground evacuation and the cab occupancy limits. Studio confirmation is a hard stop for player transport. No implementation or measurements in Stage 1.
