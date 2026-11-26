# New-player fun audit

**Scope:** static walkthrough from client/server source and current UI flow. This is not a Roblox Studio playtest. The game’s existing economy, services, goals, progression, vehicles, and city systems are substantial; this audit focuses on what a first-time player can understand and reach.

## First 60 seconds

1. The player joins a 128×128 procedural build map and sees the city HUD/loading overlay. No title screen, goal card, or guided “start here” prompt is created before the full HUD.
2. The first orientation cue is the tutorial banner, which may depend on the saved tutorial state. Its first step describes WASD, right mouse, and scroll; it does not point at the actual camera or construction control.
3. The tutorial then tells players to press 1 and drag to place a road, and press 2–4 and drag to zone. The dock also contains category/context actions, so keyboard shortcuts and the HUD expose two competing interaction models.
4. Each simulation tick is five seconds at speed 1. The first building requires a correctly connected road and zone and can take at least one or more ticks; there is no guaranteed quick-start grid or starter district to make growth visually immediate.
5. If the player does not know the next step, the “WHY?” demand panel and event center contain useful diagnostic data, but they are not the initial call to action.

**Likely quit points:** waiting for the city to grow without a clear progress state; choosing among many tools; placing a zone that does not touch road frontage; early maintenance reducing the treasury; and a first mobile interaction that requires hidden shortcuts or accurate map taps.

## Core loop assessment

| Loop link | Current source behavior | Fun/retention assessment |
|---|---|---|
| Build | Placement previews and cost estimates exist; server validates placement and price. | Good foundation. Utility/building previews do not consistently show exact invalid footprint/connection reasons before commit. |
| City grows | Aggregate simulation creates and upgrades buildings, populates jobs/homes, and computes demand. | Strong simulation foundation, but growth is indirect and may be slow or invisible to a new player. |
| Feedback | Actions often show service result messages; HUD updates money/population and the WHY panel explains demand factors. | Useful data exists, but no simple “first home completed” celebration or direct next-action guidance is guaranteed. |
| Reward | First Steps yields $500 after one road and zone; subsequent population/jobs/utilities milestones reward cash. | Server-validated milestone structure is sound. The first reward’s visual notification competes with system toasts and needs playtest pacing. |
| New want | Goals, city stages, events, districts, transit, and mega-projects create longer aspirations. | Good breadth; many systems arrive before the early loop is taught. No clear 2-minute / session / long-term goal layering in the first screen. |

The first satisfying city-growth moment is not guaranteed to land within 60–90 seconds. With a five-second tick, correct road adjacency, demand, and services, growth may happen quickly, but starting layout, placement order, and demand can stretch it. No measured first-building time exists.

## Ranked fun/friction findings

| Priority | Finding | Player impact | Fix direction |
|---|---|---|---|
| **P0** | The first action is unclear: broad HUD + keyboard-oriented tutorial without a single primary action or guided camera focus. | New players can spend their first minute reading/guessing instead of building. | Give one prominent “Build a road” cue, highlight the exact dock button/plot, and advance from actual server state. |
| **P0** | Mobile construction accepts touch placement, but the tutorial and camera guidance privilege desktop, while safe-area and phone-sized usability are unverified. | The main loop may technically accept touch while remaining difficult to discover/control on a phone. | Teach the bottom dock, provide touch-first camera pan and safe-area layout, enlarge first-session targets, and verify on device emulator before claiming mobile readiness. |
| **P1** | Tutorial asks for camera, road, zoning, growth, budget, power, sewage, transit, and save in sequence. | The steps front-load systems not needed to enjoy the first ten minutes; save/manual test can become a blocker. | Shorten the required path to road → residential zone → first building/citizens → first milestone. Move utilities/transit/save to optional contextual lessons. |
| **P1** | First growth has no guaranteed starter grid, pre-sized plot, or compact quick-start option. | Players wait or place infrastructure inefficiently; failure feels like the simulator is idle. | Create a safe starter plot/preset and tune only after measuring first-building time. Do not change starting cash without an economy playtest. |
| **P1** | Failure strings are present (“Insufficient funds”, “No road here”, etc.) but are inconsistent and do not identify the exact blocking cell or next action. | Players see rejection without learning how to recover. | Normalize server action results into plain-language guidance; preview exact footprint/connectivity constraints and focus a marker on a blocking cell. |
| **P1** | No “what should I do next?” action is wired to real demand, utilities, traffic, and balance. | The player can reach a stalled city with no obvious recovery. | Derive one actionable advisor item from existing `demandFactors`, `demandReasons`, utility, traffic, and budget snapshots; add a focus/tool action. |
| **P2** | Milestones and events exist, but the HUD can emphasize dashboards instead of readable celebration and one next goal. | Reward moments may be missed among data panels/toasts. | Add lightweight milestone banner and short/medium/long goal grouping; keep rewards server-authoritative. |
| **P2** | A broke/no-income recovery path is not obvious from the onboarding flow. | A misbuilt first city may become a dead end for a short-session player. | Offer reversible recovery (sell/bulldoze with transparent refund or a non-exploitative loan) only after economy analysis; don’t grant money from a client request. |
| **P2** | UI icon set/labels and dock density may be difficult to scan on phone-sized screens. | Tool discovery and touch accuracy suffer. | Prioritize 4–6 first-session tools, show names/cost/help, add large targets and UI scale/safe areas, then retain full dock for advanced play. |
| **P3** | No photo mode, report card, daily challenge, city card, or clear session-end recap. | Weaker return reason and sharing loop after the core loop works. | Add after onboarding, saves, and mobile are stable; gate global leaderboards behind request-budget and privacy review. |

## Missing feedback and pacing

- Cost previews exist for roads/zones/utilities and tool tiles display cost/affordability. Server rejection messages are passed to toasts. This is a solid base.
- Building/first-citizen/milestone moments are not consistently celebrated with a dedicated visual state; money ticks are primarily numeric HUD updates.
- Tutorial verification is stronger than a simple “Next” sequence, but the required chain is long and oriented to a manager familiar with simulation games.
- `SIM_TICK_INTERVAL` is five seconds, and the tutorial does not promise when the first building should arrive. Measure median and 90th percentile time-to-first-building before tuning budget/growth.
- Daily/weekly challenges, report cards, scenarios, sandbox toggle, and shareable city cards are not part of the current release loop.

## Mobile / short-session assessment

- Landscape orientation is configured and the camera has pinch-to-zoom and smoothing.
- `PlacementController` accepts `UserInputType.Touch` for placement and drag completion. Camera pinch zoom exists, but the original tutorial did not explain touch controls and camera pan still relies on keyboard/edge pan; comfortable touch-only play is not verified.
- Responsive safe-area handling, UI scale slider, gamepad focus flow, and one-handed 5-minute completion are unverified or absent.
- Do not claim mobile-ready until a phone-sized emulator passes: first road, first zone, cancel/retry, inspect, key panels, camera pan/zoom, and save status.

## Prioritized fix plan (fun + publishability)

1. Add a short first-session path with exact tool/plot highlights and state verification. Keep service/transit lessons optional.
2. Add touch-first placement/camera controls and mobile-safe HUD sizing. Test desktop and mobile before balancing further.
3. Guarantee a readable early growth path and milestone payoff, tuning starter cash/plot only with measured economy behavior.
4. Extend the existing WHY panel with a data-driven next-action suggestion/tool jump, then add consistent plain-language placement failures with focus markers. The first advisor implementation is best-effort and does not replace server placement validation.
5. Add lightweight building/milestone/money feedback, then scenarios/report cards/photo mode once save slots, city ownership, and performance budgets are stable.

## Confidence limits

This report is a code-path audit, not player research. It does not establish actual comprehension, retention, first-building time, economy balance, touch playability, server performance, or a Roblox Studio test result. The design should be validated with new players and a separate test experience.
