# New building types — Part 1 proposal

**Base:** feature/new-building-types at 9ac3a7f. The isolated worktree was clean before and after the build.
**Verification:** Rojo printed “Built project to CitySimulator.rbxlx”. Studio and new compatibility tests are Not run.

## Current save behavior

BuildingService.luau:988–1026 serializes the numeric instance ID, cell, zone, level, capacity, occupied count, status, upgrade and abandonment progress, land value, operational state, style seed and optional large-building record. BuildingService.luau:1099–1129 reconstructs runtime records, deriving a seed from coordinates when absent. BuildingDefs.luau:3–5 and :143–156 describe seed-based presentation names. The existing numeric ID identifies an individual building. There is no persisted generic definition ID for ordinary zoned buildings. The tower is a special case with a validated largeBuilding.templateId and rotation.

SaveValidator.luau:530–625 rebuilds each ordinary record from a field allowlist. An unknown extra defId on an otherwise valid v4/v5 record is stripped. The building can survive as its base zone and level, including its saved numeric capacity, but its identity is lost and a successful subsequent autosave can erase the extra ID. Encoding the type as a new zone is worse because the valid-zone guard can skip the whole record. An unknown tower template is rejected. Civic records have a separate kind whitelist and reconstruction path (SaveValidator.luau:739–754). Extending that enum has its own skip risk.

SaveValidator.luau:160–170 rejects versions above the supported ceiling. Its :239–241 writer chooses v5 for towers and v4 otherwise. SaveDataService.luau:1225–1272 validates and applies the city, with a separate tower flag gate. Its :836 and :880–883 guard writes and autosave with successful-load state. The guard cannot save data a validator accepted and normalized away.

The checked-in pre-v5 parent of 3e09aa3 and baseline 23f0b9f both reconstruct zoned records without a definition field and reject a schema above their supported version. Thus an accepted-version blob can lose the field on rewrite in these revisions too. A v6 blob is rejected by those readers and by 9ac3a7f. The Roblox version history was not inspected. Match any intended rollback place to its source and verify its loader before deployment.

## Save strategy and rollback

| Approach | Flag off in a new build | Rollback and older code |
| --- | --- | --- |
| Lazy v6 with strict validation | v1–v5 follow their current rules. A v6 city with new types refuses to open with a clear message. Unknown types reject. | A verified v4/v5 reader refuses v6. Restoring playability on the old build requires a verified pre-v6 backup. |
| Same-version inert placeholders | A new reader could retain raw records, reserve their cells, and exclude them from simulation. It must merge them losslessly on every write. | Old readers can accept the city and strip the field or skip the row. This fails the rollback requirement. |
| Lazy v6 plus inert placeholders | Could allow partial city play if all placement, footprint, occupancy, and save paths account for reserved cells. | Old readers still refuse v6. The additional placeholder behavior increases the chance of overlap and accidental rewrites. |

**Recommend lazy v6 with whole-slot refusal.** One optional additive field on an ordinary zoned building record, **definitionId: string**. Stable config IDs for the first three types are row_house, corner_shop, and light_workshop. Keep every existing field, including capacity and styleSeed. A known ID must match its zone and a 1×1 record. A v6 city can also contain an existing flagged tower, subject to its current validations. No extra keys, migration markers, slot or lease changes.

Scan raw building records for definitionId before any record can be skipped or normalized. Reject a wrong type, bad version, unknown ID, or invalid typed row with the slot untouched. Refuse a v6 city while the feature is off and surface the reason before world initialization. Apply the same validation to imports, backups and migration reads through existing validation hooks. Confirm those hooks preserve the failure without changing the storage protocol. New builds should read v1–v5 as today. Only a payload containing typed records writes v6. After explicit normal demolition of the last typed record, a full validated snapshot may return to v4 or v5 according to existing tower rules. Rollback without that explicit removal requires the verified pre-v6 slot backup. Retain a verified current v6 backup too so later progress can be recovered when moving forward.

## First catalog and balance

All rows are proposed values for level 1. Unmodified values come from the named existing systems. Each type grows by the existing zoned simulation after the player chooses a supported tool for an empty lot. Before accepting that tool design, prove the existing validated request can carry the selection without changing its contract. If it cannot, use the existing zoning tools with server-side selection at first growth, or stop for a UX decision. Do not add a persisted empty-lot preference. Later levels use the ordinary 8/14/22/34 capacity ladder and standard upgrade conditions. Keep the type stable on upgrade.

| Name | Zone / tile | Footprint | Earliest unlock | Housing / jobs | Utility and service effects | Upkeep / land value | Growth |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Row House | Residential / Zoning | 1×1 | After first home exists | 5 / 0 | Existing residential power, water and sewage formulas with effective capacity and occupancy. No service coverage bonus. | 1.875 per budget tick. Existing residential land value calculation, zero extra bonus. | Existing residential zoning eligibility, demand and road checks. Standard utility and upgrade checks. |
| Corner Shop | Commercial / Zoning | 1×1 | Growing Town | 0 / 5 | Existing commercial utility and service rules. No extra coverage or revenue stream. | 1.875 per tick. Existing commercial land value calculation, zero extra bonus. | Ordinary commercial demand, road and zoning checks. Standard utility and upgrade checks. |
| Light Workshop | Industrial / Zoning | 1×1 | Growing Town | 0 / 3 | Existing industrial utility, service and pollution formulas. No extra coverage or pollution modifier. | 1.125 per tick. Existing industrial land value calculation, zero extra bonus. | Ordinary industrial demand, road and zoning checks. Standard utility and upgrade checks. |

Config.BUILDING_LEVELS gives 4 capacity for an ordinary level-1 building. Config.BUILDING_MAINTENANCE gives 1.5. Proposed upkeep scales the level-1 baseline by capacity, keeping 0.375 per capacity. The current $50 zone charge is shared. Proposed capacity per $100 zoned is 10 for row house and shop, 6 for workshop, and 8 for ordinary zoning. The +25% density trades for +25% upkeep and the existing per-capacity loads. The workshop gives up 25% capacity for 25% lower upkeep and a smaller capacity-driven load. Replay the same growing city and measure filled positions, actual utilities, recurring budget, and land value before approving the workshop. Cut it if its lower bills fail to matter in practice. No extra land value or service effect means no stacking bonus. Preserve the existing demolition and zone refund paths and verify repeated place/remove cannot return more than the original cost. Keep one EconomyService balance.

Use existing Config growth thresholds and UtilityService.buildingDemands (UtilityService.luau:629). The first-home gate can reuse the first-city predicate. Growing Town uses GoalConfig (40 population, 40 happiness, 15 roads). Evaluate unlock on the server at selection or first growth, keep existing typed buildings when city stats fall, and avoid a new persisted unlock bit. Before implementing, check the zoning validation and placement path for occupancy, adjacency, charge and mixed-cell paint behavior. Dock tiles show the name, $50 per cell, effect, and actual requirement in a 44 px minimum touch target. Use the current inspect fields to show real occupancy, jobs, utilities, and status.

Exclude low-rise and mid-rise residential, supermarket, low and mid-rise office, general light industry, warehouses, cafes and restaurants from this batch because they duplicate the proposed simulation tradeoffs or existing levels. Exclude libraries, parks and plazas, transit stations, and fire/police/clinic variants from this batch because their service, tourism or transit catalogs have distinct persist/restore paths outside the proposed zoned record gate. Exclude hotels as a new lodging simulation and farms as a resource simulation. Existing attractions retain their current behavior.

## Visuals, entry, and provenance

At 9ac3a7f, Architecture.decorate is a default-off additive exterior kit. It supplies base trim, bays, canopy/cornice, industrial roof details and signs using Parts. Civic and attraction calls use Medium. BuildingVisualFactory owns the zoned front door and InteriorDoor prompt (lines 285–294 and 552–585). InteriorService resolves that anchor and checks the existing entrance rules. InteriorRoom.build provides Home, Apartments, Shop and Office. Industrial office entry is a remake-flag pilot; large tower entry has its own flag. The shared universal entrance described in PROGRESS_F is unfinished. Civic and attraction exteriors at this base do not imply public entry.

Row House reuses Home with row-style trim, Corner Shop reuses Shop with a shopfront and readable sign, and Light Workshop reuses Office for a roadside lobby. All three are candidates for entry using the zoned doorway path, existing server checks and room caps. The workshop remains subject to industrial entry rules until approved and verified. Use original Parts, the stable saved seed, type, level, district styling and existing road direction. Reuse or replace detail Parts within the existing tier ceiling rather than stacking a second kit. FacadeStyle targets Low/Medium/High of 12/18/18, 14/24/24, 20/46/46, 28/78/78 and 34/118/118 by level. The committed remake has separate additive detail counts. They are not measured whole-model totals. Count finished models with both relevant flags on, preserve low detail at distance, and defer any type that exceeds the agreed ceiling.

**Pending, not committed:** Architecture's public entrance registry, public-door prompts and cleanup; civic and attraction registration and evacuation integration; clinic, classroom, fire, police, waste and attraction furnishing; exit markers and touch-facing checks; revised porch/awning/canopy details; Visit home suggestion and the later HUD overhaul. None is a prerequisite for the first catalog. PHASE18_PROPOSAL describes future rooms and entrance design. PROGRESS_F and BUILDING_VARIANTS distinguish committed decoration counts from still-pending Studio results.

## Verification and risks

SaveValidator and LargeBuildingRules tests cover legacy and tower compatibility and footprint/refund rules. FacadeStyle tests compare zone and level across visual buckets; Architecture tests cover determinism and detail bounds. FirstCityRules tests cover growth/advisor predicates. These suites do not measure full per-type simulation results.

Before any content lands, test v1–v5 parity, v6 round trip with and without a tower, missing/unknown/wrong-type IDs and invalid typed records, flag-off refusal, and a frozen v4/v5 reader fixture. Assert zero slot and summary writes after rejection across periodic save, manual save, leave and shutdown. Add coverage for last-type demolition and version downgrade, existing migration/backup readers, size limits, unlock regression, painting and charging valid cells only, budget and job allocation, utility and pollution math, refund and undo/redo. Compare flag-off output before and after. In a disposable private Studio place, test silhouettes, counts, doors and exits, occupied demolition, respawn, two clients, and touch. Studio results are Not run.

The highest risks are loss through older writers accepting mislabeled payloads, serializers omitting the new field, partial world application after an invalid record, stale backup recovery and user confusion if a flag-off city cannot open. Gate rollout on lossless save/load, verification of the actual rollback reader, and a rehearsed backup restore.

## Decisions for approval

1. Approve lazy v6, optional definitionId, whole-slot refusal for unknown types and when the flag is off, and return to the prior schema after normal removal of the last typed building.
2. Approve the three initial candidates, the proposed balance bounds and the first-home/Growing Town gates. Decide whether to cut the workshop if its simulated tradeoff is weak.
3. If the existing zoning request cannot express the choice, approve server-side selection at first growth or defer the catalog UI to a separate decision.
4. Approve the zoned entry path and full-model ceilings. Decide independently what to do with the pending main-tree work.
5. Identify the actual private rollback place revision and approve the pre-enable backup and restore rehearsal before any Studio rollout.

Part 1 only. No source implementation or Studio testing.
