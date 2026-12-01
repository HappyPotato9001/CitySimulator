# First city observer sheet

Allow ten minutes in a fresh Slot 1 at speed 1. Start with a desktop baseline and a landscape phone run. For the uncoached run, ask a player unfamiliar with the game to start a city. With a younger tester, have them participate with appropriate permission. Avoid collecting names or recording video by default.

- Device, input, screen preset, build date or hash, start time
- Time from slot click to playable HUD
- First valid road, first adjacent residential zone, first home, first milestone
- First power source, first supplied home, first water source, first supplied water
- First 25 residents and first 100 residents, or “not reached”
- Did the player notice build cost, confirm/cancel, first-home feedback, or the next goal?
- For each stumble, note the timestamp, intended action, actual result, what the player thought happened, and whether they recovered without help
- Mark mistaps, off-road zoning, unclear affordances, and unexpected mode changes
- Record when they said they were stuck or wanted to quit, and what they chose to build next

Ask after the run what they were trying to do at the first confusing moment and what made the city feel like it had started. Report observed times separately from code estimates.

## Phone observation prompts

Use landscape on a real phone with a disposable city. Record phone model, screen orientation and visual tier. Let the player proceed without coaching. Mark when they open the construction tray, discover the Help button, confirm a road, and find the first valid utility connection. Ask what they intended whenever they pause for 20 seconds. Stop at ten minutes and mark unmet milestones as unreached.

## Current timing and tuning decision

| Value | Old | New | Reason |
|---|---|---|---|
| Simulation tick | 5 seconds | 5 seconds | A valid road or zone applies on confirmation. A new eligible building and valid utility connections resolve on simulation updates. |
| First-home residential demand floor | 25 | 25 | An eligible home can appear by the next tick once zoning and frontage are valid. Observe whether players reach that point around 55–85 seconds. |
| Starting funds | 100,000 | 100,000 | Keep the existing tutorial budget while collecting phone data. |
| Level 1 residential capacity | 4 | 4 | The 100-resident milestone needs 25 full Level 1 buildings or fewer with upgrades. Timing depends on occupancy and player choices. |
