# Phase 18 — Single-cell building interiors

## Scope

Citizen mode supports road-facing entrances on ordinary single-cell homes, apartments, shops, and offices. A Level 4–5 office is eligible when it occupies one cell. Industrial, civic, utility, mega-project, and large-footprint models have no new interiors in this phase. Phase 11 listed police and hospital rooms, but its entry resolver only routed residential and commercial buildings. The separate tower proposal and any save-schema work are outside this phase.

The original entry prompt polled for new models and was centered on the building body. It used shared type rooms and lacked door distance and on-foot checks. F could invoke exit and vehicle actions but did not locate an entrance. The room now follows the building ID, and all input routes request the same server action.

## Controls and rooms

- Walk up to the lit road-facing entrance in Citizen mode. Use F, gamepad X, the native prompt, or the 48-pixel-high mobile **Enter building** button.
- Leave through the **Street** prompt, the persistent 44-pixel-high **Exit** button, F, or gamepad X. Citizen movement and the active view mode continue indoors. Door and fade effects respect Reduced Motion.
- Each building has a shared transient floor at Y=400, a deterministic palette and mirrored furniture arrangement derived from its existing seed, and a lit route to the door. Rooms have no audio assets. The door has an empty audio attachment. The shop status reflects simulation operational state. The city has no separate opening-hours schedule.
- The HUD shows the real name, floor, resident occupancy or filled jobs, and a controls hint. At Medium and High, an occupied building can have one static cosmetic citizen figure reusing the outdoor presentation geometry. It has no gameplay role.
- Normal caps are three active rooms and eight occupants per room. Host Low caps are one room and four occupants. Changing to Low clears active rooms before applying the lower caps. Rooms disappear after the last occupant leaves. No interior state enters the save format.

| Room | Medium/High Parts, up to | Low Parts |
| --- | ---: | ---: |
| Home | 20 | 16 |
| Apartments | 20 | 16 |
| Shop | 24 | 16 |
| Office | 21 | 17 |

Counts are source estimates and include the two-Part figure at the normal maximum. The resulting maximum is 72 room Parts on Medium/High and 17 on Low, excluding players and exterior doors. In Studio, inspect the `Interiors` folder for `ActiveInteriors`, `InteriorOccupants`, and `InteriorParts`. There are no counters in live servers.

## Remote validation

| Remote | Payload | Server checks | Effect |
| --- | --- | --- | --- |
| EnterInterior | Exactly one nonempty building ID string, up to 128 bytes | Existing global payload and rate guard plus an endpoint bucket of 3 requests with 2 tokens/second refill. Requires a ready city, Citizen mode, no vehicle occupancy, a living unseated character, an existing eligible building with a live door, finite position within 12 studs on the doorway side, no existing session, and capacity. Numeric IDs, NaN, infinity, and additional arguments are rejected. | Creates or reuses the room, then moves the character to a server-selected spawn. Generation failure cleans up the partial model. |
| ExitInterior | No arguments | Existing global guard plus an independent endpoint bucket of 3 requests with 2 tokens/second refill. Extra arguments are rejected. Requires an interior session for the caller. Exit stays available away from the pad and during a closed session. | Returns the caller to their server-recorded exterior position and releases membership. |

Lifecycle evacuations run directly on the server without consuming the player's remote budget. Demolition evacuates before destroying the exterior. Mode changes exit through the existing mode service before applying the requested mode. Death and character removal release membership and queue an exterior return for the next character. Disconnect releases membership and destroys an empty room. A watchdog restores a player if the room disappears or the character leaves its bounds. Host departure evacuates occupants and shows a session-end screen with **Return to Menu**. The button requests a fresh session through Roblox teleport and displays a retry message on failure. Use a private published test experience to verify teleport. Shutdown evacuates remaining occupants in a close callback.

## Verification

- Rojo place build passed.
- Luau syntax/bytecode compilation passed for eleven touched source and test files.
- Lune passed 20 pure checks for eligibility input, range, deterministic variants, capacity, spawn-slot reuse, and the rate limiter.
- Targeted StyLua passed for the new interior modules, rewritten InteriorService, and the Lune test. Repository-wide formatting is outside this phase.
- Selene could not obtain its Roblox API dump. The standalone analyzer lacks Roblox types and Rojo module paths.
- Desktop, mobile, gamepad, multiplayer, real teleport, evacuation, and save behavior in Roblox Studio are **Not run**. See [TEST_PLAN.md](TEST_PLAN.md).
