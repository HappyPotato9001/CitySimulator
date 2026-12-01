# Phase 18 proposal: walk-in large buildings

**Status:** proposal only. No code or save data was changed for this proposal. All Studio behavior and performance estimates below are **not run**.

## Recommendation

Use the **hybrid interior model (C)** for purpose-built large buildings. Keep ordinary zoned buildings on the current shared, instanced-room system in `InteriorService`. A large building gets a real ground-floor lobby integrated into its exterior shell; a small, shared upper-floor module is created on demand and reached by elevator or stairs. The upper module is transient and shared by players in that building. Do not hollow every ordinary building.

For the first implementation, make one **2×2 visitor landmark** enterable by extending an existing staged MegaProject path. Do not yet make all residential/commercial growth buildings multi-cell. Prove cell reservation, demolition, shared interiors, cleanup, and mobile performance first. Then add 2×2 apartments/offices/hospitals, 3×3 malls/hotels/stations, and only later 4×4 landmarks. A 4×4 building touches 16 simulation cells, so it should be a separate measured gate.

## 1. Large buildings and footprint rules

### Current code boundaries

- `MegaProjectService` already has square `footprintCells`, checks map bounds and occupied cells, accepts road access from any footprint cell, marks all cells during construction, and can remove a project by clicking any of its cells. Existing projects are 1×1 or 2×2. Completed multi-cell projects currently leave `mega_pad:` markers in secondary cells.
- Ordinary `BuildingService` records and indexes each building at one `(x,z)` cell. `GridService`, `ZoningService`, `BuildingVisualFactory`, status checks, occupancy, and demolition likewise assume one anchor cell. Level size currently changes the *visual scale*, not the simulation footprint.
- `PlacementRules` is a best-effort **client zone-preview** helper, not authoritative building-placement validation. Server placement and occupancy checks remain authoritative.
- Utility facilities have their own multi-cell footprint pattern. `RoadService` and `RoadNetworkService` model road cells and pathing; a building footprint should not add vertices or edges to the road graph.
- `ConstructionHistoryService` is session-only and currently records road, zone, and terrain operations. It does not record ordinary building growth or MegaProject placement/completion as an atomic undo item.

### Target model

Extract/reuse the MegaProject footprint pattern as a shared rectangle helper (width/depth, cell list, bounds, perimeter). Keep the server as the source of truth. Each building has one stable anchor and reserves every footprint cell to the same building ID. Clicking or querying any reserved cell resolves to the anchor record. Reject overlaps with roads, buildings, utility conduits/facilities, bus stops, incompatible zones, and map edges. Do not silently clip a footprint.

Road frontage is satisfied when at least one cell on the building perimeter has an allowed zoning road beside it; the entry side is selected from that frontage. Do not require every perimeter side to touch a road. Utility demand and service coverage are evaluated once for the building anchor (or its declared service point), with building capacity/demand sized by a fixed template. Do not count one large building once per occupied cell. `RoadNetworkService` remains road-only; transit access can use the frontage/service point.

Apply the model by building class:

| Footprint | Proposed uses | Gate |
| --- | --- | --- |
| 2×2 | Landmark pilot; later tower/apartment, office, hospital | First multi-cell building pilot |
| 3×3 | Mall, hotel, major station | After save, frontage, utility, and bulldoze tests pass |
| 4×4 | Signature landmark, terminal/station complex | After mobile performance and large-city save-size tests pass |

Placement previews must inspect all cells and show one valid/invalid result. This is advisory only; the server repeats validation. Zoning should reserve or consume all cells with matching zone type, then associate each zone cell with the same building ID. Any remaining zone-cell behavior must be explicit; it must not leave clickable ghost zones beneath the building.

Demolition from any covered cell resolves and removes the whole building atomically: clear all grid indexes, zone links, prompts, model/interior references, and service caches; update economy once; return the one building-level refund. Existing “demolish building then remove zone at clicked cell” logic needs a full-footprint-safe transaction. Undo/redo must capture one immutable building snapshot plus all occupied-cell and cost changes, and either restore every cell or restore none. The current history service has no building/MegaProject record, so large construction must not pretend to be undoable until that support exists. Minimal pilot may explicitly disable undo for the whole staged project with a clear message; preferably add one atomic “cancel project” history entry before allowing undo.

### Additive save shape

Recommended next implementation schema: **v5**, with optional footprint/template data on building records. Example only:

```lua
{
  id = "b42",
  x = 64, z = 63,                 -- stable anchor cell
  zoneType = "Commercial",
  level = 1,
  -- existing fields remain unchanged
  footprint = { width = 3, depth = 3 },
  buildingKind = "Mall",
  styleSeed = 927451,
}
```

`footprint` and `buildingKind` are optional. A v1–v4 building with no footprint restores as `{width=1, depth=1}` and retains its current zone type, capacity, occupancy, and appearance seed. The v5 validator must clamp allowed dimensions to approved templates, reject duplicate/overlapping/out-of-bounds footprints as a whole building, and never restore a partial building. A failed validation/load must retain the existing fail-safe behavior. `InteriorService` state, generated furniture choices, door state, elevator selection, and player locations are **not saved**. Only the building record and any existing real city simulation fields are saved.

Each successfully completed MegaProject or large building should update the normal dirty-save path. In-progress projects may continue using their existing `megaProjects` save list. Interior instantiation must not mark the city dirty.

## 2. Interior model, entry, and cleanup

Choose **C: hybrid**. Today `InteriorService` builds six shared rooms at `INTERIOR_Y` and teleports players into a room by type. Entrances are prompts attached to a solid building `Body`; the request path shown in source calls `InteriorService.enter` and does not itself validate distance. This is an important security and collision gate before expanding entry.

For large shells, build an actual ground-floor lobby with a door opening and safe walkable collision. Avoid leaving a solid collidable `Body` blocking the lobby; use a small number of wall/floor/ceiling parts around the interior volume. Keep the same exterior entrance direction as the road-frontage calculation. Upper floors are generated into a temporary module only after a player selects a floor. On exit, return them to a server-recorded exterior pad near the same entrance.

Entry flow:

1. A `ProximityPrompt` at the visible door is the main control; Roblox prompts provide a touch action on supported devices. The client may also show a touch entry button, but it only requests entry.
2. The server checks that the building still exists and supports an interior, the character is alive and on foot, the player is within a short server-measured distance of that building’s entrance, and the entry request is rate-limited.
3. The server owns the building-to-interior mapping, floor selection, occupant set, and return position. Client arguments never choose a spawn CFrame or create room parts.
4. Create one shared interior context per building when the first player enters. Other players entering that building join the same context. Set a recommended cap of **3 active building interiors per server** initially; multiple players can share each one. If all contexts are occupied, show a plain “This building is busy; try again shortly” message.
5. Destroy the upper-floor module and empty interior context after the last occupant exits, leaves, respawns, dies, or disconnects. Clear the session on every exit path.

On demolition, first close the entrance, mark the context as closing, move occupants to a validated exterior return point (or a safe city spawn if the entrance cell is no longer safe), clear occupant mappings, then remove interior parts and the building. If evacuation cannot complete, defer destruction briefly and retry; never leave a player stranded in a destroyed building.

On host leave, follow the existing save-and-end shared-session rule: stop new entries, attempt the host city save, then evacuate guests out of transient interior contexts and end the shared city session. Do not transfer the host’s world to a guest, save interior state, or load a guest’s personal city into the old session. If save fails, preserve current save failure behavior and do not report unsaved changes as saved. The exact guest-facing end screen is a release decision.

## 3. Content by building type

All content can use anchored `Part`s, built-in materials, and Frame UI; use a fixed palette and deterministic placements. Generate from a stable integer seed derived from saved `styleSeed`, `buildingKind`, anchor coordinates, and a stable hash. Use a local `Random.new(seed)`; do not consume shared simulation randomness. Clamp furniture counts and keep clear paths from door to elevator/stairs. Avoid tiny clutter, loose physics, and interactive decorative props.

| Type | Ground lobby | On-demand upper module | Real data to display |
| --- | --- | --- | --- |
| Residential lobby/apartments | Mailboxes, seating, plant, directory | A shared sample apartment floor; no per-unit ownership | Existing building occupancy/capacity and operational status |
| Shops | Counter, shelves, display windows | Optional single sample office/storage floor | Existing commercial operation/jobs; no new sales or money |
| Offices/towers | Reception, directory, elevator | One shared office-floor template | Existing commercial jobs filled/capacity |
| Hospital | Reception, waiting seats, wayfinding | One ward-floor template | Existing civic healthcare coverage/operational status where available |
| Hotel | Reception, lounge, elevator | One sample guest-floor module | No hotel guest counts exist; show static building details only |
| Mall | Atrium, kiosk, a few storefront bays | One sampled concourse/floor module | Can reference real nearby commercial building records only after an explicit linkage design; no fictitious tenants |
| Station | Entry hall and wayfinding | One platform/concourse module | Existing transit stops/routes and operational state |
| Landmark atrium | Tall visual volume, stairs/elevator, signage | One observation/upper gallery module | Existing attraction/tourism data, read-only |

Keep first release content to the landmark pilot plus one reusable lobby/floor template. Shops/malls/hotels must not create sales, passengers, tenants, employment, or visitor counts without a server-side system that already owns those values.

## 4. Low-cost immersion

- Use `Lighting.ClockTime`/existing `EnvironmentService` day phase for a small lobby brightness/color adjustment; no separate time-of-day clock.
- Use original Part signage and SurfaceGui/BillboardGui text. Player-authored building names must pass the existing server TextService filter path.
- Use simple opaque or tinted-glass windows, lobby signage, and a few emissive accent parts. Avoid many transparent layers and many always-on-top billboards.
- Animate door/elevator panels with short server-approved tweens or client visual-only tweens; do not block entry if an animation is skipped. Honor reduced-motion settings.
- Ambient NPCs reuse bounded presentation behavior; do not create a full NPC crowd per interior. Start with none or at most two cosmetic agents in the currently loaded interior, and hide/return them on cleanup.
- Reserve a silent-safe sound slot in the content table, default empty. No sound plays until a verified approved asset exists; no invented `SoundId` values.

## 5. Interactions tied to real systems

Allowed now: enter/exit, select a floor, inspect the building, show actual occupancy/capacity, actual operational/utility state, actual healthcare coverage state, and actual station route/stop information. All values come from server-owned services.

Do **not** add checkout money, free rewards, rent, hotel check-ins, hospital treatment, passenger counts, job assignments, or shop-open toggles in the interior layer. The inspected code has aggregate building occupancy/jobs and public-service coverage/healthcare quality, but no shop transaction/business-hours system, hotel occupancy, per-citizen appointments, or hospital patient-capacity accounting. A later feature can add an interaction only when its authoritative simulation system and save policy are designed separately. No interior UI may mutate economy or employment directly.

## 6. Multiplayer ownership

The server owns footprint reservation, building kind/seed, prompt eligibility, per-building interior context, floor generation, occupants, and cleanup. Several players can walk in the same lobby and share one generated upper module. Door/elevator choices are per-player navigation requests but are validated and applied by the server. Interior content is deterministic, so all players see the same layout. Client-side lighting flourishes may vary locally but cannot change service status.

On save, export only normal persistent city data; exclude occupants and all interior runtime objects. On restore, load the building and regenerate the shell from its saved kind/footprint/seed; no one is restored inside. Host leave closes entries and ends the shared city session as described above. Demolition evacuates everyone first. Server shutdown performs the same cleanup without waiting for client confirmation.

## 7. Performance plan and budgets

These are proposed ceilings and rough estimates, not measurements (**not run**):

| Building type | Footprint | Added lobby + one active upper module ceiling | Approx. active added Parts |
| --- | ---: | ---: | ---: |
| Apartment/tower | 2×2 | 72 | 45–72 |
| Office | 2×2 | 80 | 50–80 |
| Hospital | 2×2 | 88 | 55–88 |
| Hotel | 3×3 | 88 | 55–88 |
| Mall | 3×3 | 120 | 75–120 |
| Station | 3×3 initially; 4×4 only after gate | 120 | 75–120 |
| Landmark atrium | 2×2 pilot; 4×4 later | 112 | 70–112 |

The listed ceilings include fixed interior shell, bounded furniture, labels, and one selected upper-floor module; they exclude the existing exterior building model and player characters. Permit at most **3 active contexts per server**, one upper module per context, and a configurable per-context occupant cap (recommend **8** initially). That bounds generated interior content at no more than 360 added Parts at the ceilings, excluding existing city content. Prefer simple anchored Parts, `CanCollide=false` for decorative props, `CanQuery=false` unless needed, and `CastShadow=false` for small decor. Avoid per-frame scans/tweens; create/destroy on lifecycle events.

Use `StreamingEnabled` as a world-level setting only after verifying the city and remote/interior flow with streaming. Keep interiors parented under a per-building model/location that streams sensibly; do not assume a client has the whole shell loaded. On entry, server verifies the target building exists, client waits for the interior to stream, and a timeout offers safe exit/retry. Culling: only the shared context for occupants is generated; empty contexts are destroyed; faraway exterior decor uses existing visual quality controls. Proposed low/medium/high tiers change decorative counts and lights, never occupancy or service outcomes.

Measurement procedure in a separate test place: baseline the same city with no active interiors; add one, then three simultaneous interiors at maximum allowed contents and 8 occupants each; repeat on desktop and a representative mid-range mobile device. Use MicroProfiler and Developer Console to record frame time, server heartbeat, memory, instance count, and entry/exit spikes after warm-up. Compare desktop against the 60 FPS goal (about 16.7 ms/frame) and mobile against 30 FPS (about 33.3 ms/frame). Test with streaming on and off. Reduce simultaneous contexts/content ceilings if either target misses. These targets and measurements are **not run**.

## 8. Risks, cuts, and approval gates

| Risk | Why it matters | Mitigation / cut |
| --- | --- | --- |
| Single-cell simulation assumptions | Growth, occupancy, road access, service coverage, building lookup, and demolition use anchor cells | First pilot through one existing MegaProject; do not convert all zoned growth at once |
| Partial footprint restore | Current building validator deduplicates anchor cells only; `restoreBuilding` reserves one cell | v5 validator checks all template cells before any restore; reject whole malformed record |
| Zone-linked demolition | Current bulldoze removes the building and then the clicked zone cell | Add atomic whole-footprint removal and all-cell zone unlinking before general footprints |
| Utility accounting duplication | Per-cell building IDs could multiply demand or coverage | Store one building record; resolve each reserved cell to anchor; calculate once |
| Frontage direction | Current visual factory checks neighboring roads around one cell | Derive frontage from the full perimeter and use it for door, prompt, and entrance return point |
| Undo/redo | Existing history omits building/project construction | Add atomic project/building entries or cut undo support for large projects with clear UX |
| Interior remote trust | Current entry path does not visibly validate distance in `InteriorService.enter` | Add server-side distance/rate checks before enabling large-building entry |
| Collision and streaming | Current body is solid; lobby needs a real opening, and streamed content may arrive late | Prototype one shell; add timeout/safe return; do not hollow existing buildings globally |
| Save size and old saves | Buildings are capped at 8,000; save validator has strict fields and 4 MiB cap | v5 optional template fields, legacy default 1×1, record bytes on realistic large cities; no furniture/player state |
| Mobile performance | Exterior models already use many window Parts; interiors add more | Three-context/part ceilings, quality tiers, profile before adding 4×4 |

**Cut if risk is too high:** ship only a non-interactive visual 2×2 landmark first; defer upper floors, malls/hospitals/hotels, 3×3/4×4 simulation buildings, ambient NPCs, door animations, and audio. Keep current ordinary interiors unchanged. Never trade away atomic restore/demolition, server entry validation, or safe evacuation to meet scope.

**Not run:** Roblox Studio entry/demolition/multiplayer tests, DataStore migration and old-save round trips, StreamingEnabled checks, MicroProfiler, and desktop/mobile frame-time measurements.

## Decisions needed from you

1. Approve the hybrid interior model and the **2×2 landmark pilot**, or choose another first building type.
2. Approve a **v5** optional footprint/template save field with missing footprint defaulting to 1×1, or request a schema-neutral alternative.
3. Approve the initial limits: **3 active building interiors per server**, **8 occupants per context**, and the part ceilings above; otherwise provide preferred caps.
4. For the host-leave session end, should guests be returned to the title/session end screen after safe evacuation, or simply moved to a safe city spawn before the session freezes?
5. Should large-project undo/redo be part of the first implementation gate, or should the pilot clearly exclude undo until an atomic history entry is ready?

## Interior design addendum — design only

**Status:** planning material only. No interior code, remotes, or save fields were added. All part counts are estimates (**not run**). The active footprint pilot still requires an approved building type and the Prompt C placement/demolition/save-load gate. The current recommendation is a 2×2 office tower: commercial jobs already exist in the simulation, while hotel occupancy and shop sales do not.

Only the approved pilot may receive a new walk-in lobby and per-building interior context. The other rows below describe future content candidates; they are not permission to activate those types. Ordinary one-cell buildings continue using the existing instanced-room behavior until separately approved.

### Candidate content and part ceilings

Counts are for one generated building interior, including a lobby and at most one active upper-floor module. They exclude the exterior building and characters. A building context never generates every floor at once. Low-quality values deliberately halve each per-building ceiling; low-tier server-wide context and occupant caps should also be lower than the approved normal caps of 3 contexts and 8 occupants.

| Candidate type | Candidate footprint | Interior content | Normal per-building ceiling | Low-tier ceiling |
| --- | ---: | --- | ---: | ---: |
| Residential / apartment | 2×2 for tower; ordinary homes stay on existing rooms | Entry lobby, mail wall, seating, one sample apartment floor | 64 Parts | 32 Parts |
| Shop | 2×2 for a future large shop; ordinary shops stay on existing rooms | Entry, counter, bounded shelves, one sample backroom | 64 Parts | 32 Parts |
| Office tower | 2×2 pilot candidate | Reception, directory, elevator, one office-floor module | 80 Parts | 40 Parts |
| Hospital | 2×2 | Reception, waiting area, wayfinding, one ward-floor module | 88 Parts | 44 Parts |
| Hotel | 3×3, after the 2×2 gate | Reception, lounge, one guest-floor module | 88 Parts | 44 Parts |
| Mall | 3×3, after the 2×2 gate | Compact atrium, kiosk, a few storefront bays, one concourse module | 120 Parts | 60 Parts |
| Station | 3×3, after the 2×2 gate | Entry hall, route board, one platform/concourse module | 120 Parts | 60 Parts |
| Landmark | 2×2 pilot alternative; larger sites need a later gate | Lobby/atrium, stairs or elevator, one gallery module | 112 Parts | 56 Parts |

All furniture and signs use anchored procedural Parts, built-in materials, and text UI. Use seeded placement, clear door-to-elevator paths, no loose physics, no always-on ambient NPCs in the pilot, and no audio until an approved asset exists. Values above are design ceilings, not measured targets. Normal tiers stay below these ceilings when fewer fixtures are needed. On Low quality, reduce the per-building budget and also cap the server to 1 active interior context and 4 occupants per context; the approved normal maxima remain hard caps, never targets.

### Interior HUD layout

Use a single `ScreenGui` with Roblox safe insets. Keep the interior UI lightweight and avoid covering the center of the 3D view.

```text
┌──────────────────────────────────────────────────────┐
│ [Building name]  [Floor 1 ▾]       [Exit 44×44]      │
└──────────────────────────────────────────────────────┘
                   3D interior view
      [Directory / elevator choices when nearby]
```

- Place the compact header inside the top safe area with `Theme.Space.md` outer padding and `Theme.Space.sm` between controls.
- Use `Theme.TextSize.md` for the building name, `Theme.TextSize.sm` for floor/status, `Theme.Radius.md` for the header panel, and the existing `Theme.Colors.surface`, `surfaceRaised`, `textPrimary`, and `textSecondary` roles.
- Keep Exit visible at all times, at least `Theme.Target.minTouch` (44×44) on touch devices. The floor selector and directory actions also use 44-pixel minimum targets.
- Show floor/elevator controls only while inside a supported building. Keep the directory in a small raised panel; show only data returned by authoritative existing services.
- Use a plain-language loading/failure label. If interior generation fails, never show an interior HUD or move the player inside.
- Respect `Theme.setReducedMotion`; no flashing, camera shake, or mandatory animation. Exiting must never depend on a tween completing.

### Entry, exit, and failsafe flow

The prompt and touch button are requests only; the server owns the building, interior context, occupant list, and both destination positions. Remote requests carry a building identifier or an exit request, never a client-provided CFrame or floor spawn.

```mermaid
flowchart TD
    A[Door ProximityPrompt or touch entry button] --> B[Server validates request type, finite values, rate limit]
    B --> C{Building exists, supported, player alive/on foot, within door range?}
    C -- no --> D[Return plain message; player stays outside]
    C -- yes --> E{Normal/Low context and occupant caps available?}
    E -- no --> F[Show building busy message; player stays outside]
    E -- yes --> G[Reuse shared context or reserve one and generate from stable building seed]
    G --> H{Generation and safe spawn succeeded?}
    H -- no --> I[Destroy partial objects, release reservation, report failure]
    I --> D
    H -- yes --> J[Server moves character to interior spawn and records occupant]
    J --> K[Exit button, door prompt, death, disconnect, demolition, host leave, or shutdown]
    K --> L[Server closes new entry and moves occupant to stored exterior door position]
    L --> M{Character confirmed outside?}
    M -- no --> N[Retry on CharacterAdded; fallback to safe exterior spawn]
    M -- yes --> O[Remove occupant]
    N --> O
    O --> P{Any occupants remain?}
    P -- yes --> Q[Keep shared context]
    P -- no --> R[Destroy transient upper module and release context]
    J -. save request .-> S[Save normal city fields only; do not save interior state or player position]
```

Before teleporting, keep the server-recorded exterior door position. Entry checks the building still exists, feature/type eligibility, finite arguments, alive character/root, supported mode, server-measured distance, rate limit, context cap, and occupant cap. Build the transient room inside a protected generation step before moving the character. Any error destroys partial generated instances and leaves the player outside. On exit or forced cleanup, close entry first, move every occupant outside, then clear membership and destroy the context only when empty. If the character is missing, defer to `CharacterAdded` and use a safe exterior fallback. Demolition evacuates before deleting the building; host leave evacuates guests before the already-approved session-end flow; shutdown attempts evacuation without waiting for client confirmation. Saving while inside serializes only the normal city state and never stores an interior instance, floor selection, occupant list, or player CFrame.

### Open decisions and measurement notes

- Recommended pilot: 2×2 office tower, pending your approval. Until then, no building type is enabled for new walk-in interiors.
- Keep the approved normal hard maxima at 3 active contexts per server and 8 occupants per context. Proposed Low-tier caps are 1 context and 4 occupants; verify the quality-setting path before implementation.
- All part budgets, HUD fit, touch behavior, streaming behavior, failure recovery, and multiplayer flows are **not run** in Studio. Record instance counts, server frame time, client frame time, and mobile measurements before raising any cap.
