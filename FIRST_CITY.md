# First-ten-minutes audit and tuning

## Fresh-player walkthrough

1. Open the title menu, create a city in empty Slot 1, and wait for the server to load. The current title menu has three slots. Older README release notes claimed it had no slot selector.
2. The old guide started with camera instructions and let the player continue before a world action. Roads and zones were already supported by the dock and preview, but the player could miss the adjacency rule and wait indefinitely.
3. A correct road and zone can earn First Steps before a home exists. Growth waits for the five-second simulation tick and used a chance roll for every lot. Power and water are separate sources and networks. The old guide ended before teaching either connection.
4. Deficits, utility shortages, weak demand, and disconnected lots had separate readouts. The existing WHY panel gave some guidance but could recommend a line before the player owned a source and did not point out Undo or refunds. Many placement errors explained the problem in text. They usually had no marker or returned the blocked coordinate only indirectly.
5. Preview grids, cost hints, status badges, milestone notifications, and treasury flashes already existed. The first home and crossing 100 residents lacked clear celebrations. Traffic, pedestrians, weather and night window glow are present in source. Their early visibility and tier performance require Studio evidence.

Priority by likely harm (source assessment): no road frontage or no clear next step; touch gestures accidentally committing; uncertain first-home wait; missing utility instructions; cash exhaustion or disaster; progression notices arriving separately from construction.

## Timing at speed 1

These are estimates and suggested observation windows. Road, zoning, and utility inputs depend on the player choosing a tool and finding a valid spot.

| Event | Timing assumption |
| --- | --- |
| First road | Accepted immediately. Observe whether a first-time player places it within 15–30 seconds after the HUD is ready. |
| First zone | Accepted immediately. Observe whether it lands directly beside the road within 30–60 seconds from HUD ready. |
| First Steps milestone | 0–5 seconds after road and zone are present, assuming the tick completes and the existing milestone hasn't paid. |
| First home, before | At demand 40, each eligible lot had a 14% chance per five-second tick. A single lot averaged about 36 seconds if demand stayed at 40. The actual demand formula has an empty-city bonus and penalties, so this is a comparison, not a fixed spawn timer. |
| First home, after | An eligible residential lot at demand 25+ gets a guaranteed growth roll when processed. Allow one five-second tick for an ordinary early neighborhood, plus the player's road and zoning time. The universal six-buildings-per-tick cap still applies. |
| First supplied power / water | No fixed wait beyond the next five-second tick once a source, line, and served building are valid. Observe roughly 1–3 minutes per network setup after the first home as a test window. |
| 100 population | A Level 1 home has four slots. Even at full occupancy, 25 such homes are required, or fewer with upgrades. A single road strip has no reliable ETA. Record the actual time or mark unreached at 10 minutes. |

## Tuning changes

| Value | Old | New | Reason |
| --- | --- | --- | --- |
| Guide's road | Default Standard, $100/cell | Existing Local, $60/cell | Lower the cost of the first block without changing prices or the normal selection. |
| First eligible home | 0.35 × demand/100 per eligible lot each tick | Guaranteed roll when the city has zero homes and residential demand is at least 25 | Reduce waiting after correct zoning. Ordinary growth and the global per-tick cap remain the same. |
| Disaster grace | No age grace | Through simulated day 120, 600 seconds at speed 1 | Give new players time to establish utilities. Uses existing city day. |
| Growing Neighborhood milestone | 50 residents | 25 residents | Make the next milestone more reachable. Its existing one-shot reward is unchanged. |
| Next move congestion trigger | None | 70/100 | Surface a road suggestion when congestion is high. |
| Feedback master volume | No slider | 80% initial session value | Reserve an adjustable gain for approved audio. All five slots are empty. |

Starting funds remain $100,000. Zone prices, plant and tower prices, milestone reward amounts, and baseline demand are unchanged.

## Rejections and recovery

The placement UI maps common funds, out-of-map, blocked footprint, missing access, invalid zone, and empty demolition failures to player-facing guidance. Road, zoning, and utility errors use the blocking coordinate where the server reports it. Other placement failures mark the attempted tile when one is available. Actions outside placement still use their existing messages. Utility shortages appear in the guide and Next move panel because they are simulation conditions.

Players with assets can use Undo on a recent eligible action or recover part of an existing road's build cost. Road demolition returns the existing 25%. This remains a partial refund, and it does not help a player who has no refundable assets, no eligible Undo history, and no income. That case needs a separately approved recovery design. No grant or reward source was added.

City stages and milestones already expose progress. The Goals panel now leads with the next unearned milestone and current city stage. City stages do not gate the dock's ordinary construction tools, so there are no newly unlocked tools to highlight on stage changes. Dock selection still highlights the tool selected by the guide or Next move button.

## Release judgment

**No-Go for verified first-ten-minutes quality** until desktop, phone emulator, and an uncoached new-player run are recorded. See [TEST_PLAN.md](TEST_PLAN.md#first-ten-minutes) and [FIRST_CITY_OBSERVER.md](FIRST_CITY_OBSERVER.md).
