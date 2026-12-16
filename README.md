# CitySimulator (Working Title: City Foundry — `v1.0.0` Release Candidate)

> **Current Status:** Production `ReleaseConfig` defaults are locked; local compile/test/Rojo gates are the publish gate for uploading a **private test** place.
> **Launch Verdict:** **Ready to publish to a private test experience.** Keep the experience Private until the 9 manual Roblox Studio tests below pass — then open public access.

---

## Part 1 — Open & Set Up a Private Test Place in Roblox Studio

1. **Build the Roblox place file** (run in PowerShell inside the `CitySimulator` folder):
   ```powershell
   rojo build default.project.json -o CitySimulator.rbxlx
   ```
   *(If you edit code live later, run `rojo serve` and connect from Studio.)*
2. **Open `CitySimulator.rbxlx` in Roblox Studio.**
3. **Publish to a SEPARATE private test experience:**
   - Go to **File → Publish to Roblox As… → Create new game** (name it e.g. `CityFoundry-PrivateTest`).
   - Keep it **Private** so only your test accounts can join.
   - **Never** run destructive save/migration tests on your live production experience.
4. **Enable DataStores in Studio for this test place:**
   - Open **Home → Game Settings → Security**.
   - Turn **ON** **Enable Studio Access to API Services** and click **Save**.

---

## Part 2 — Run These 9 Tests in Roblox Studio (In This Exact Order)

Mark each test **Passed** in [TEST_PLAN.md](TEST_PLAN.md) as you finish it. Do not launch publicly until all 9 pass.

### Step 1: Slot & Migration Tests (`SLOT-1..10`, `MIG-1..7`, `DS-1`, `TEXT-1`, `REM-1`)
- Create cities in **Slot 1, Slot 2, and Slot 3** with different names/roads; leave and rejoin to confirm each slot loads its own city without mixing data.
- Delete a slot by typing its exact city name; confirm it moves to a **>=30-day recovery backup** and does not disappear silently.
- Open the **same slot in two servers** at the same time (or two clients on two test servers) and confirm the second server is blocked from stealing the lock while the first is open.
- Verify failed loads never overwrite a good slot with a blank city.
- Test copying old legacy saves (`u_<UserId>`, v1–v4 and 1 corrupt save) into Slot 1 and confirm the old `u_<UserId>` key stays untouched.
- Verify city/district/bus-route names filter cleanly through Roblox `TextService`, and verify invalid/pre-ready/rapid save requests are rejected cleanly without server errors.

### Step 2: Tower Save / Load With Flag ON and OFF (`TWR-1..3`)
- Open `src/shared/ReleaseConfig.luau`, temporarily set `ENABLE_LARGE_BUILDINGS = true`, and rebuild (`rojo build`).
- Place a **2×2 Commercial office tower** (needs road frontage on the right edge), check rotation/refund, save, leave, and rejoin to confirm it loads as schema **v5** while normal cities without towers stay **v4**.
- Now set `ENABLE_LARGE_BUILDINGS = false`, rebuild, and try loading the tower city: confirm it **refuses cleanly** with a plain message and **does not overwrite** your tower save. *(Leave the flag `false` when done.)*

### Step 3: Entering Buildings — Desktop, Mobile Emulator, & Two Clients (`Phase 18 Interiors`)
- Switch to **Citizen mode** (`M`), walk to a lit residential/commercial door, and enter via the prompt or `F` (or **Enter building** on touch).
- Confirm Floor 1 shows real building stats, first/third person (`V`) works, and the **Exit** button returns you outside the same building.
- **Mobile & tablet emulator:** Run **Test → Device** (phone + tablet landscape), enter a building, walk around, move away from the door, and tap **Exit**. Check safe areas and reduced motion.
- **Two clients (`Test → Start Server` + 2 Players):** Both players enter the same building and see each other; have one exit, switch to **Manager** (`M`), and bulldoze it — confirm the other player is safely evacuated outside before the building vanishes. Also verify caps (`3` rooms / `8` people normal; `1` room / `4` people on Low quality).

### Step 4: Host Leave (`MP-1..3`, `SLOT-9`)
- Start a **2-client** session with the guest inside a building.
- Have the **host leave** (test both when the final save succeeds and when you force/simulate a final save failure).
- Confirm the guest is safely evacuated outside, sees the **"City session ended"** screen with the accurate save message (`saved` vs `could not be saved`), cannot build or steal the lock early, and **Return to Menu** teleports properly inside the private published experience.

### Step 5: DataStore Outage (`DS-2`, `DS-3`, `SLOT-5`)
- Disable **Enable Studio Access to API Services**, start Play Solo, and confirm the title menu warns that saves are **temporary for this Studio session** (rather than silently wiping cloud saves).
- Re-enable API Services and verify your previously saved cloud city is still 100% intact.
- Confirm any simulated DataStore read/write failure leaves the last good save untouched and leaves no partial migration markers.

### Step 6: HUD Flag ON and OFF (`HUD-1`)
- With `ENABLE_HUD_LAYOUT = false` (default), verify desktop and phone emulator have **one** `CityHUD`, zero overlapping panels, and everything fits inside screen safe areas.
- Temporarily set `ENABLE_HUD_LAYOUT = true`, check building **Overview / Details** tabs and the desktop right-side **Views** rail for overlaps, then set `ENABLE_HUD_LAYOUT = false` again.

### Step 7: Real Phone Test (`MOB-1..3`)
- Open the private test experience on a **real lower-end phone** in landscape.
- Check notches/safe areas, button tap sizes (`>= 44×44` px), touch hold tooltips (press-and-hold 0.3s), single-finger placement vs **two-finger camera pan**.
- Create a **brand-new city** on the phone and check **Settings**: confirm Visual Quality starts on **Low (1)**. Change it to Medium (`2`), save, and rejoin to confirm your saved choice is kept.
- Play for 10 minutes in a medium city and check frame rate, heat, and controls.

### Step 8: MicroProfiler Captures at 3 City Sizes (`SIZE-1`, `PERF-1..3`)
- In Studio **Server Command Bar** (on a test city only):
  ```lua
  local StudioPerfHarness = require(game.ServerScriptService.Server.Services.StudioPerfHarness)
  StudioPerfHarness.spawnSyntheticCity("small") -- repeat with "medium", then "large"
  ```
- Wait 60 seconds per size, press **Ctrl+F6** (MicroProfiler), and record server tick time, client FPS/frame time, memory, and Part/vehicle/ped counts across Low/Medium/High quality. Run `StudioPerfHarness.clearSyntheticCity()` when done.
- Copy `tests/StudioSaveSizeHarness.server.luau` into `ServerScriptService` in Studio, run once, and record the Studio `HttpService:JSONEncode` byte counts for Small, Medium, and Large (`SIZE-1`).

### Step 9: Watch 1 New Player for 10 Minutes (`FIRST_CITY_OBSERVER.md`)
- Have someone who has never played the game start a fresh **Slot 1** city on speed `1`.
- Print/use [FIRST_CITY_OBSERVER.md](FIRST_CITY_OBSERVER.md) and **do not help them**. Time how long it takes to build their first road, zone, home (goal: 60–90s), power, water, and 100 residents, and write down anywhere they get confused or stuck.

---

## Part 3 — Decisions & Assets You Need to Choose

1. **Verify the existing emergency bond.** Run ECO-1 with a disposable test city.


2. **Pick your final game name & store art** ([ASSETS_NEEDED.md](ASSETS_NEEDED.md), [release/LISTING.md](release/LISTING.md)):
   - Replace the working name `"City Simulator"` / `"City Foundry"` with your final cleared public title, icon, and thumbnails.
3. **Optional — Add UI sounds:**
   - Sound slots in [src/shared/FeedbackSounds.luau](src/shared/FeedbackSounds.luau) are intentionally blank (`""`) so nothing errors. If you want click/build/alert sounds, upload licensed audio to Roblox and paste the `rbxassetid://...` IDs there.
4. **Optional — Stop Git CRLF/blank-line warnings on Windows:**
   - Run once inside this repo folder:
     ```powershell
     git config --local core.autocrlf input
     ```

---

## Part 4 — Go-Live Checklist (Creator Dashboard)

Only do this **after** Parts 1–3 are complete and every Step 1–9 above is **Passed**:

1. **Double-check `src/shared/ReleaseConfig.luau`:** Make sure all 7 experimental flags (`ENABLE_ANALYTICS`, `ENABLE_MONETIZATION`, `ENABLE_EXTERNAL_ASSET_LOADING`, `ENABLE_LARGE_BUILDINGS`, `ENABLE_FACADE_STYLES`, `ENABLE_TOWER_INTERIORS`, `ENABLE_HUD_LAYOUT`) are **`false`** (unless you explicitly finished testing and approved turning one on).
2. **Fill out Creator Dashboard:**
   - Set final Title, Description, Icon, Thumbnails, and Genres/Tags.
   - Set **Max Players** based on your 2+ client / MicroProfiler results (remember: 1 shared host city per server).
   - Select **Supported Devices** (Desktop + Phone/Tablet after Step 7 passes; keep Gamepad notes accurate since grid tile placement is mouse/touch only).
   - Complete the **Content Maturity Questionnaire** honestly (city/district/route names use Roblox `TextService` filtering; shared co-op city; no monetization/external links).
   - Complete **Privacy / Data notes** (see [PUBLISHING.md](PUBLISHING.md): city saves + 30-day delete backups + retained migration staging copies in Roblox DataStores only; `ReleaseAnalytics` is OFF by default and stores zero personal data).
3. **Merge & publish to production:** Merge `rc/closeout` into `main` when ready, rebuild `CitySimulator.rbxlx`, and publish to your live experience with a small tester group first before opening public access.
4. **If anything breaks live:** Immediately set the experience **Private** in Creator Dashboard, **never** run a reset/migration against live DataStores, and roll back to the previous working version in Creator Dashboard Version History (note: read [PUBLISHING.md](PUBLISHING.md) before turning on v5 towers, because v4 servers cannot open v5 tower saves).

---

## Part 5 — Quick Reference & Docs

### Key Folders (`default.project.json`)
- `src/shared` → `ReplicatedStorage.Shared` (configs, pure slot/migration/deletion/validation rules)
- `src/server` → `ServerScriptService.Server` (authoritative city simulation, DataStore saves, remote security)
- `src/client` → `StarterPlayerScripts.Client` (HUD, placement preview, camera, touch/gamepad controls)
- `tests/` → 8 automated Lune pure-logic suites + Studio harnesses (excluded from published `.rbxlx`)

### Controls
- `1–5` build tools · `M` switch Manager / Citizen · `F` enter/exit building or vehicle · `V` city views / 1st-3rd person · `U` utilities · `T` transit · `B` budget · `N` overview · `I` infra · `J` events · `G` mega-projects · `H` help · `Ctrl+Z` / `Ctrl+Y` undo/redo

### Verify Locally Anytime
```powershell
rojo build default.project.json -o CitySimulator.rbxlx
.tools/stylua.exe --check src tests
.tools/selene.exe src
Get-ChildItem tests\*.test.luau | ForEach-Object { .tools/lune.exe run $_.FullName }
```

### Detailed Documentation
- [TEST_PLAN.md](TEST_PLAN.md) — Ordered 9-step Studio test sequence and results ledger
- [PUBLISHING.md](PUBLISHING.md) — Creator Dashboard checklist, privacy/data retention, emergency & v5 rollback runbooks
- [QUALITY_SCORECARD.md](QUALITY_SCORECARD.md) — Verified RC scores, known issues, blockers
- [REMOTE_AUDIT.md](REMOTE_AUDIT.md) — Full security audit of all 69 remotes and server caps
- [ECONOMY_RECOVERY_PROPOSAL.md](ECONOMY_RECOVERY_PROPOSAL.md) — 3 options for broke-with-no-income recovery
- [RELEASE_NOTES.md](RELEASE_NOTES.md) — Complete `1.0.0` Release Candidate changelog
- [PHASE18.md](PHASE18.md) / [FIRST_CITY.md](FIRST_CITY.md) / [ASSETS_NEEDED.md](ASSETS_NEEDED.md)

### Project phases

| Phase | Source features |
|---|---|
| 10–12 | Day/night visuals, travel modes, traffic and citizen presentation |
| 13–14 | Terrain, major construction, city events, regional trade and goals |
| 15–17 | Management HUD, vehicle and visual polish, release hardening |
| 18 | Building interiors, optional tower pilot and first-city guidance |

The current branch includes the emergency bond implementation. ECO-1 remains a private Studio check.
