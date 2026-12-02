# Character scale checkpoint

- Done: clean models/walkin-buildings baseline. Rojo output: Building project 'CitySimulator' / Built project to CitySimulator.rbxlx.
- Done: proposal, dimensional bounds, source locations, lifecycle and measurement plan.
- BLOCKED: server scaling, camera and interaction integration pending a Studio rig measurement and successful restoration at 0.12, per explicit Studio/trap hard stop. No prototype flag is active or implemented.
- Studio: Not run. No code batch; formatter, linter, analyzer and Lune not run for the proposal.
### Scale probe Rojo (exit 0)
~~~text
Building project 'CitySimulator'
Built project to CitySimulator.rbxlx
~~~
### Scale probe StyLua (exit 0)
~~~text
~~~
### Scale probe Selene (exit 0)
~~~text
Results:
0 errors
0 warnings
0 parse errors
~~~
### Scale probe Analyzer (exit 1)
~~~text
./src/server/Services/StudioScaleProbe.luau(4,23): TypeError: Unknown require: unsupported path
./src/server/Services/StudioScaleProbe.luau(3,20): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(4,31): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(6,25): TypeError: Unknown type 'Model'
./src/server/Services/StudioScaleProbe.luau(18,4): TypeError: Key 'RigType' is missing from 'true', 'userdata', 'number', 'string', 'thread', 'buffer', 'function' in the type '~(false?)'
./src/server/Services/StudioScaleProbe.luau(18,24): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(18,53): TypeError: Key 'AutomaticScalingEnabled' not found in table '{ read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(24,15): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(25,16): TypeError: Unknown global 'workspace'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(26,23): TypeError: Unknown type 'NumberValue'
./src/server/Services/StudioScaleProbe.luau(28,18): TypeError: Key 'FindFirstChild' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(32,3): TypeError: Unknown global 'task'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(37,3): TypeError: Unknown global 'task'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(42,3): TypeError: Unknown global 'task'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(48,29): TypeError: Operator '-' could not be applied to operands of types { read X: number, read Y: number } and { read X: number, read Y: number }; there is no corresponding overload for __sub
./src/server/Services/StudioScaleProbe.luau(48,28): TypeError: Type 'sub<{ read X: number, read Y: number }, { read X: number, read Y: number }>' does not have key 'Magnitude'
~~~
### Scale probe Lune (exit 0)
~~~text
Architecture: 330 catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior
PASS missing fields mean no bond
PASS NaN/inf/negative sanitized
PASS total owed is principal + 10%
PASS eligible when broke with no income
PASS eligible at $149
PASS refused at $150
PASS refused with positive income
PASS refused on NaN money
PASS refused on NaN income
PASS issue sets debt and count
PASS second bond refused (lifetime cap)
PASS refused after repaid (cap still 1)
PASS refused while debt outstanding
PASS repay 15% of income
PASS repay capped by debt
PASS repay never makes money negative
PASS no repay when money <= 0
PASS no repay without income
PASS no repay when debt cleared
PASS no repay on NaN income
PASS repayment converges to exactly total owed
EmergencyBondRules: 21 checks passed
90 fixed facade mappings passed
PASS flag OFF reproduces baseline unchanged
PASS LOD budgets and monotonic scaling checks passed
PASS variant functional equivalence & seed determinism passed
PASS guide requires road, zone, home, supplied power, and supplied water
PASS first-home boost requires an eligible lot and never boosts an existing housing stock
PASS advice prioritizes verified needs and uses the existing refund path
PASS placement rejection messages explain the next action
PASS mobile default visualQuality preserves saved values and applies only to new mobile cities
PASS Normal permits the third room
PASS Normal rejects a fourth room
PASS Existing room admits an eighth occupant
PASS Normal rejects a ninth occupant
PASS Low rejects a second room
PASS Low permits the fourth occupant
PASS Low rejects a fifth occupant
PASS Known seed maps to a stable variant
PASS Different seeds vary the layout
PASS Valid building ID accepted
PASS Empty and oversized IDs rejected
PASS Numeric, NaN, infinite and table IDs rejected
PASS Front door reach includes the exact limit
PASS Distant and behind-door positions rejected
PASS Non-finite positions rejected
PASS Negative distance, -inf frontage, and NaN frontage rejected
PASS Tower upper floor counts toward active room cap (Normal 3, Low 1)
PASS Tower interiors flag defaults OFF
PASS Three requests fit in the burst
PASS Fourth request is rejected
PASS One token refills after half a second
PASS Reuses the vacated spawn without duplicating the third player's slot
PASS Full spawn rows have no free spot
PASS walking onto the exit mat returns to the street
PASS entry spawn and next room cannot trigger the mat
25 interior checks passed
PASS 2x2 Commercial placement with frontage succeeds
PASS footprint resolves to four unique cells
PASS rotation turns the frontage edge
PASS rotation rejects frontage on the wrong edge
PASS overlap on any reserved cell is rejected
PASS mixed zoning is rejected
PASS partial footprint at map edge is rejected
PASS tower cost uses the four existing zone-cell prices
PASS refund uses the existing demolition rate
PASS demolish refund never exceeds construction cost (no money exploit)
PASS all four cardinal rotations accepted and invalid/non-finite rotations rejected
PASS utility overlap on footprint is rejected
PASS bus stop overlap on footprint is rejected
PASS road overlap on footprint is rejected
14 large-building rule checks passed
PASS pilot defaults off; baseline simulation and save source comparison
PASS large buildings default flag is OFF
PASS v1 ordinary save loads unchanged as v4
PASS v2 ordinary save loads unchanged as v4
PASS v3 ordinary save loads unchanged as v4
PASS v4 ordinary save loads unchanged as v4
PASS lazy bump keeps ordinary cities at v4
PASS lazy bump writes v5 only when a large building is present
PASS lazy bump returns to v4 after tower removal
PASS old v4 loader rejects v5 save (fails closed)
PASS v5 JSON round trip validates cleanly
PASS flag OFF refuses loading tower city so tower data is preserved
PASS v5 round trip preserves anchor, templateId, rotation, and occupancy
PASS corrupt v5 bad templateId rejected
PASS corrupt v5 bad rotation rejected
PASS corrupt v5 non-Commercial tower rejected
PASS corrupt v5 incomplete footprint zone rejected
PASS corrupt v5 1x1 overlap on tower footprint rejected
PASS corrupt v5 road overlap rejected
PASS corrupt v5 bus stop overlap rejected
PASS corrupt v5 without large building rejected
PASS v4 save containing largeBuilding rejected
PASS corrupt v5 non-level-5 tower rejected
PASS nonintegral schema version rejected
PASS createEmpty stays v4 with unset visualQuality
PASS existing save with visualQuality=2 stays 2
PASS existing save with visualQuality=1 stays 1
PASS existing save with visualQuality=3 stays 3
PASS legacy v3 save missing visualQuality stays nil (runtime defaults to 2)
PASS save without bond keeps fields absent and stays v4
PASS bond fields round-trip and stay v4
PASS invalid bond fields are clamped, not rejected
31 SaveValidator v1-v5 checks passed
PASS delete stores verified backup then tombstones slot
PASS tombstone includes backup checksum, deletedAt, app and schema versions
PASS restore accepts the matching tombstone
PASS restore refuses a live slot
PASS repeated delete resumes without changing the tombstone
PASS restore refuses a mismatched tombstone
PASS restore refuses a corrupt backup
PASS replaceTombstoneTransform atomically replaces matching tombstone
PASS replaceTombstoneTransform cancels if slot was restored concurrently
PASS replaceTombstoneTransform cancels on mismatched tombstone
PASS backupKey fits within 50 chars for 16-digit UserId
PASS deleting slot 1 requests preserving completed migration tombstone
PASS interruption after backup leaves live city and retry completes
PASS interruption after tombstone finishes index on retry
PASS slot race creates a newer verified backup before retry
PASS newer backup is never overwritten by older data
PASS lease expiry mid-delete prevents tombstone
17 pure deletion checks passed
PASS legacy v1 copies and verifies
PASS legacy v1 updates index only after copy verification
PASS legacy v2 copies and verifies
PASS legacy v2 updates index only after copy verification
PASS legacy v3 copies and verifies
PASS legacy v3 updates index only after copy verification
PASS legacy v4 copies and verifies
PASS legacy v4 updates index only after copy verification
PASS corrupt legacy is preserved without slot write
PASS migration double-run recognizes the same copy
PASS migration never changes the legacy source
PASS valid occupied slot is never overwritten by legacy copy
PASS mid-migration failure resumes from stage without replacing verified slot
PASS crash after markerless verification resumes into marker step
PASS markerless slot checksum conflict stops without overwrite
PASS index failure retries without replacing verified slot
PASS crash after verified stage write safely retries
PASS crash after marker write resumes only from staging
PASS crash after completed index retains staging
PASS corrupt stage fails closed during copying retry
PASS bad initial staging read leaves slot and index untouched
PASS failed index read prevents legacy read and all copying
PASS migration marker survives autosave snapshot without aliasing
PASS retry after complete ignores stage and performs no write
PASS rejoin after complete ignores stage and performs no write
PASS legacy changing mid-migration: staging wins and legacy is never reread
PASS missing staging during copying retry fails closed without rereading legacy
27 pure migration checks passed
PASS slot city keys are distinct
PASS slot key stays separate from legacy key
PASS index has exactly three empty slots
PASS empty slot allows new city
PASS occupied slot disallows new city
PASS copying migration slot blocks new city
PASS empty slot may retain completed migration tombstone
PASS valid index belongs to owner
PASS index rejects another owner
PASS index retains the optional completion flag
PASS create preserves the retained staging reference
PASS autosave preserves the retained staging reference
PASS delete preserves the retained staging reference
PASS restore preserves the retained staging reference
PASS rejects retained value boolean
PASS rejects retained value string
PASS rejects retained value number
PASS active lease contention never steals lock
PASS expired lease can be replaced
PASS wrong token cannot release lease
PASS release writes an expired lease and permits immediate reacquisition
PASS lease owner can renew only their lease
PASS other session cannot renew lease
PASS failed load blocks all writes
PASS write cannot target an inactive slot
PASS write can target the successfully loaded slot
PASS soft-delete backup retention is at least 30 days
PASS migrationStageKey fits within 50 chars for 16-digit UserId
28 pure slot checks passed
~~~
Probe invocation and physical doorway traversal: Not run by Codex. User reports passing checks. Probe measures model bounds on an anchored clone, not collision, locomotion or seating.

## Six-scale sweep — local verification; Studio Not run
### Rojo (exit 0)
~~~text
Building project 'CitySimulator'
Built project to CitySimulator.rbxlx
~~~
### StyLua (exit 0)
~~~text
~~~
### Selene (exit 1)
~~~text
error[incorrect_standard_library_use]: standard library function `assert` requires 2 parameters, 1 passed
   ┌─ tests/ScaleProbeClearance.test.luau:11:2
   │
11 │     assert(math.abs(side - case[3]) < 1e-9 and math.abs(top - case[4]) < 1e-9 and fits == case[5])
   │     ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
   │
   = A failed assertion without a message is unhelpful to users.

Results:
1 errors
0 warnings
0 parse errors
~~~
### Analyzer (exit 1)
~~~text
./src/server/Services/StudioScaleProbe.luau(4,23): TypeError: Unknown require: unsupported path
./src/server/Services/StudioScaleProbe.luau(6,19): TypeError: Unknown require: unsupported path
./src/server/Services/StudioScaleProbe.luau(3,20): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(4,31): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(6,27): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(8,25): TypeError: Unknown type 'Model'
./src/server/Services/StudioScaleProbe.luau(10,13): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(24,4): TypeError: Key 'RigType' is missing from 'true', 'userdata', 'number', 'string', 'thread', 'buffer', 'function' in the type '~(false?)'
./src/server/Services/StudioScaleProbe.luau(24,24): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(24,53): TypeError: Key 'AutomaticScalingEnabled' not found in table '{ read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(31,35): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(32,16): TypeError: Unknown global 'workspace'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(36,18): TypeError: Key 'FindFirstChild' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(41,3): TypeError: Unknown global 'task'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(43,15): TypeError: Key 'HipHeight' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(44,19): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(45,18): TypeError: Unknown global 'workspace'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(47,4): TypeError: Type function instance concat<string, T> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/StudioScaleProbe.luau(50,5): TypeError: Key 'WalkSpeed' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(51,14): TypeError: Key 'UseJumpPower' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(52,5): TypeError: Key 'JumpPower' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(53,5): TypeError: Key 'JumpHeight' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(51,5): TypeError: Expected this to be 'string', but got 'unknown'
./src/server/Services/StudioScaleProbe.luau(56,5): TypeError: Expected this to be 'string', but got 'unknown'
./src/server/Services/StudioScaleProbe.luau(62,32): TypeError: Unknown type 'Vector3'
./src/server/Services/StudioScaleProbe.luau(69,4): TypeError: Unknown global 'task'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(71,22): TypeError: Key 'HipHeight' not found in table '{ read AutomaticScalingEnabled: ~(false?), read RigType: unknown }'
./src/server/Services/StudioScaleProbe.luau(78,4): TypeError: Unknown global 'task'; consider assigning to it first
./src/server/Services/StudioScaleProbe.luau(79,17): TypeError: Operator '-' could not be applied to operands of types { read X: number, read Y: number, read Z: number } & { read X: unknown, read Y: unknown } and { read X: number, read Y: number, read Z: number } & { read X: unknown, read Y: unknown }; there is no corresponding overload for __sub
./src/server/Services/StudioScaleProbe.luau(79,16): TypeError: Type 'sub<{ read X: number, read Y: number, read Z: number } & { read X: unknown, read Y: unknown }, { read X: number, read Y: number, read Z: number } & { read X: unknown, read Y: unknown }>' does not have key 'Magnitude'
./src/server/Services/StudioScaleProbe.luau(89,17): TypeError: Operator '/' could not be applied to operands of types { read X: number, read Y: number, read Z: number } & { read X: unknown, read Y: unknown } and { read X: number, read Y: number, read Z: number } & { read X: unknown, read Y: unknown }; there is no corresponding overload for __div
./src/server/Services/StudioScaleProbe.luau(85,6): TypeError: Expected this to be 'number', but got 'unknown'
./src/server/Services/StudioScaleProbe.luau(86,6): TypeError: Expected this to be 'string', but got 'unknown'
./src/server/Services/StudioScaleProbe.luau(87,6): TypeError: Expected this to be 'string', but got 'unknown'
./src/server/Services/StudioScaleProbe.luau(88,6): TypeError: Expected this to be 'string', but got 'unknown'
./src/server/Services/StudioScaleProbe.luau(89,6): TypeError: Expected this to be 'string', but got 'unknown'
./src/server/Services/StudioScaleProbe.luau(95,6): TypeError: Expected this to be 'string', but got 'unknown'
~~~
### Lune (exit 0)
~~~text
Architecture: 330 catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior
PASS missing fields mean no bond
PASS NaN/inf/negative sanitized
PASS total owed is principal + 10%
PASS eligible when broke with no income
PASS eligible at $149
PASS refused at $150
PASS refused with positive income
PASS refused on NaN money
PASS refused on NaN income
PASS issue sets debt and count
PASS second bond refused (lifetime cap)
PASS refused after repaid (cap still 1)
PASS refused while debt outstanding
PASS repay 15% of income
PASS repay capped by debt
PASS repay never makes money negative
PASS no repay when money <= 0
PASS no repay without income
PASS no repay when debt cleared
PASS no repay on NaN income
PASS repayment converges to exactly total owed
EmergencyBondRules: 21 checks passed
90 fixed facade mappings passed
PASS flag OFF reproduces baseline unchanged
PASS LOD budgets and monotonic scaling checks passed
PASS variant functional equivalence & seed determinism passed
PASS guide requires road, zone, home, supplied power, and supplied water
PASS first-home boost requires an eligible lot and never boosts an existing housing stock
PASS advice prioritizes verified needs and uses the existing refund path
PASS placement rejection messages explain the next action
PASS mobile default visualQuality preserves saved values and applies only to new mobile cities
PASS Normal permits the third room
PASS Normal rejects a fourth room
PASS Existing room admits an eighth occupant
PASS Normal rejects a ninth occupant
PASS Low rejects a second room
PASS Low permits the fourth occupant
PASS Low rejects a fifth occupant
PASS Known seed maps to a stable variant
PASS Different seeds vary the layout
PASS Valid building ID accepted
PASS Empty and oversized IDs rejected
PASS Numeric, NaN, infinite and table IDs rejected
PASS Front door reach includes the exact limit
PASS Distant and behind-door positions rejected
PASS Non-finite positions rejected
PASS Negative distance, -inf frontage, and NaN frontage rejected
PASS Tower upper floor counts toward active room cap (Normal 3, Low 1)
PASS Tower interiors flag defaults OFF
PASS Three requests fit in the burst
PASS Fourth request is rejected
PASS One token refills after half a second
PASS Reuses the vacated spawn without duplicating the third player's slot
PASS Full spawn rows have no free spot
PASS walking onto the exit mat returns to the street
PASS entry spawn and next room cannot trigger the mat
25 interior checks passed
PASS 2x2 Commercial placement with frontage succeeds
PASS footprint resolves to four unique cells
PASS rotation turns the frontage edge
PASS rotation rejects frontage on the wrong edge
PASS overlap on any reserved cell is rejected
PASS mixed zoning is rejected
PASS partial footprint at map edge is rejected
PASS tower cost uses the four existing zone-cell prices
PASS refund uses the existing demolition rate
PASS demolish refund never exceeds construction cost (no money exploit)
PASS all four cardinal rotations accepted and invalid/non-finite rotations rejected
PASS utility overlap on footprint is rejected
PASS bus stop overlap on footprint is rejected
PASS road overlap on footprint is rejected
14 large-building rule checks passed
PASS pilot defaults off; baseline simulation and save source comparison
PASS large buildings default flag is OFF
PASS v1 ordinary save loads unchanged as v4
PASS v2 ordinary save loads unchanged as v4
PASS v3 ordinary save loads unchanged as v4
PASS v4 ordinary save loads unchanged as v4
PASS lazy bump keeps ordinary cities at v4
PASS lazy bump writes v5 only when a large building is present
PASS lazy bump returns to v4 after tower removal
PASS old v4 loader rejects v5 save (fails closed)
PASS v5 JSON round trip validates cleanly
PASS flag OFF refuses loading tower city so tower data is preserved
PASS v5 round trip preserves anchor, templateId, rotation, and occupancy
PASS corrupt v5 bad templateId rejected
PASS corrupt v5 bad rotation rejected
PASS corrupt v5 non-Commercial tower rejected
PASS corrupt v5 incomplete footprint zone rejected
PASS corrupt v5 1x1 overlap on tower footprint rejected
PASS corrupt v5 road overlap rejected
PASS corrupt v5 bus stop overlap rejected
PASS corrupt v5 without large building rejected
PASS v4 save containing largeBuilding rejected
PASS corrupt v5 non-level-5 tower rejected
PASS nonintegral schema version rejected
PASS createEmpty stays v4 with unset visualQuality
PASS existing save with visualQuality=2 stays 2
PASS existing save with visualQuality=1 stays 1
PASS existing save with visualQuality=3 stays 3
PASS legacy v3 save missing visualQuality stays nil (runtime defaults to 2)
PASS save without bond keeps fields absent and stays v4
PASS bond fields round-trip and stay v4
PASS invalid bond fields are clamped, not rejected
31 SaveValidator v1-v5 checks passed
PASS four doorway clearance cases
PASS delete stores verified backup then tombstones slot
PASS tombstone includes backup checksum, deletedAt, app and schema versions
PASS restore accepts the matching tombstone
PASS restore refuses a live slot
PASS repeated delete resumes without changing the tombstone
PASS restore refuses a mismatched tombstone
PASS restore refuses a corrupt backup
PASS replaceTombstoneTransform atomically replaces matching tombstone
PASS replaceTombstoneTransform cancels if slot was restored concurrently
PASS replaceTombstoneTransform cancels on mismatched tombstone
PASS backupKey fits within 50 chars for 16-digit UserId
PASS deleting slot 1 requests preserving completed migration tombstone
PASS interruption after backup leaves live city and retry completes
PASS interruption after tombstone finishes index on retry
PASS slot race creates a newer verified backup before retry
PASS newer backup is never overwritten by older data
PASS lease expiry mid-delete prevents tombstone
17 pure deletion checks passed
PASS legacy v1 copies and verifies
PASS legacy v1 updates index only after copy verification
PASS legacy v2 copies and verifies
PASS legacy v2 updates index only after copy verification
PASS legacy v3 copies and verifies
PASS legacy v3 updates index only after copy verification
PASS legacy v4 copies and verifies
PASS legacy v4 updates index only after copy verification
PASS corrupt legacy is preserved without slot write
PASS migration double-run recognizes the same copy
PASS migration never changes the legacy source
PASS valid occupied slot is never overwritten by legacy copy
PASS mid-migration failure resumes from stage without replacing verified slot
PASS crash after markerless verification resumes into marker step
PASS markerless slot checksum conflict stops without overwrite
PASS index failure retries without replacing verified slot
PASS crash after verified stage write safely retries
PASS crash after marker write resumes only from staging
PASS crash after completed index retains staging
PASS corrupt stage fails closed during copying retry
PASS bad initial staging read leaves slot and index untouched
PASS failed index read prevents legacy read and all copying
PASS migration marker survives autosave snapshot without aliasing
PASS retry after complete ignores stage and performs no write
PASS rejoin after complete ignores stage and performs no write
PASS legacy changing mid-migration: staging wins and legacy is never reread
PASS missing staging during copying retry fails closed without rereading legacy
27 pure migration checks passed
PASS slot city keys are distinct
PASS slot key stays separate from legacy key
PASS index has exactly three empty slots
PASS empty slot allows new city
PASS occupied slot disallows new city
PASS copying migration slot blocks new city
PASS empty slot may retain completed migration tombstone
PASS valid index belongs to owner
PASS index rejects another owner
PASS index retains the optional completion flag
PASS create preserves the retained staging reference
PASS autosave preserves the retained staging reference
PASS delete preserves the retained staging reference
PASS restore preserves the retained staging reference
PASS rejects retained value boolean
PASS rejects retained value string
PASS rejects retained value number
PASS active lease contention never steals lock
PASS expired lease can be replaced
PASS wrong token cannot release lease
PASS release writes an expired lease and permits immediate reacquisition
PASS lease owner can renew only their lease
PASS other session cannot renew lease
PASS failed load blocks all writes
PASS write cannot target an inactive slot
PASS write can target the successfully loaded slot
PASS soft-delete backup retention is at least 30 days
PASS migrationStageKey fits within 50 chars for 16-digit UserId
28 pure slot checks passed
~~~

Retest: StyLua exit 0. Selene: 0 errors / 0 warnings / 0 parse errors. Lune: PASS four doorway clearance cases.
