# Phase 16 — Visual and Gameplay Overhaul

## 1. Original problems found

- Phase 15 UI (dock / theme / components) was already present; boot hardening from the emergency repair remains.
- Buildings were procedural Parts but residential roofs were flat prisms (not true pitched roofs); frontage/balconies ignored road facing.
- Roads were single asphalt Parts with a simple center line; no curbs, edge lines, or intersection crosswalks in `RoadService`.
- AI and playable vehicles used separate crude Part kits with inconsistent proportions.
- Construction dock mixed transit/landscaping into Buildings; inspect competed with the demand panel for left-side space.

Historical note: this report was written before the current Git history was established. The repository now has committed history; use `git log` for the current record.

## 2. Files changed or created

| File | Action |
|------|--------|
| `src/client/UI/ConstructionDock.luau` | Transit + Landscaping categories |
| `src/shared/IconConfig.luau` | Category icons for Transit / Landscaping |
| `src/client/Controllers/UIController.luau` | Inspect hides demand; T opens Transit |
| `src/server/Services/BuildingVisualFactory.luau` | WedgePart roofs, stoop, door frame, road-facing balcony/frontage |
| `src/server/Services/RoadService.luau` | Edge lines, curbs, crosswalks; cleanup on remove |
| `src/server/Services/VehicleVisualKit.luau` | **New** shared AI vehicle Part kit |
| `src/server/Services/TrafficSimulationService.luau` | Uses VehicleVisualKit |
| `src/server/Services/PlayableVehicleService.luau` | Richer playable car kit |
| `PHASE16.md` | This report |

## 3. UI improvements

- Construction categories now include **Transit** and **Landscaping** (compact contextual panels only).
- Selecting a building shows the left inspect panel and temporarily hides the demand strip.
- Esc / cancel behavior from Phase 15 preserved.
- Theme remains charcoal/slate with muted blue accents; no invented image asset IDs.

## 4. Building and road improvements

**Buildings**

- Residential L1–L2: real `WedgePart` gabled roofs (ridge oriented to face the road).
- Door frame + stoop; road-facing balcony + rail; frontage strip toward nearest road.
- Existing status billboards and utility-shortage tinting preserved.

**Roads**

- Center markings shortened (dashed look) on straight multi-lane segments.
- White edge lines + concrete curbs on zoning-friendly roads.
- Crosswalk stripes at intersections (degree ≥ 3).
- Graph / placement / save fields unchanged (`RoadTypeId`, elevation, one-way).

## 5. Vehicle functionality

- **AI traffic:** `VehicleVisualKit` provides body, cabin, cab, wheels, lights, bumpers; layout updates each step; still anchored path-following with lane offset, occupancy, and `MAX_ACTIVE_VEHICLES` (80).
- **Playable cars:** hood, glass cabin, scaled wheels, headlights/taillights; same `VehicleSeat` + ProximityPrompt enter/exit.
- Emergency AI vehicles get a lightbar when flagged.

## 6. Fully implemented vs placeholders

| Item | Status |
|------|--------|
| City-management HUD / dock | Implemented (Phase 15 + 16 polish) |
| Pitched residential roofs | Implemented |
| Road curbs / edges / crosswalks | Implemented |
| Shared AI vehicle visuals | Implemented |
| Playable car visual upgrade | Implemented |
| Curved roads | Not implemented (straight grid segments only) |
| MeshPart / Marketplace assets | Not used (procedural Parts only) |
| Pedestrians | Not added |
| Full physics AI driving | Not implemented (anchored pathing remains) |

## 7. Remaining limitations / errors

- Runtime Play in Roblox Studio was **not** executed here — only `rojo build` + static review.
- WedgePart roof orientation may need a Studio eye-check on a few variants.
- Intersection curb logic draws both axes (dense detail); acceptable at normal camera distance.
- No verified `rbxassetid` icons yet — glyphs/swatches only.

## 8. Manual Studio test checklist

1. Rojo Live Sync → Play.
2. Confirm HUD: top bar + bottom dock; Output shows client/server ready lines.
3. Place residential zone → buildings grow with pitched roofs and road-facing doors.
4. Place multi-lane roads → center dashes, edge lines, curbs; intersections show crosswalks.
5. Watch AI traffic on roads — vehicles stay on lanes; brake lights brighter when waiting.
6. Enter a playable car (ProximityPrompt) → drive → exit; controls restore.
7. Dock → Transit → bus stop / route; Landscaping → tree.
8. Select a building → left inspect; demand panel hides; Close restores demand in Manager mode.
9. Respawn → no duplicate `CityHUD`.
10. Save / reload city → roads and buildings still present (schema unchanged).
