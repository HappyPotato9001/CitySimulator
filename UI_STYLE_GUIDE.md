# CitySimulator UI Style Guide

This guide describes the shared UI system used by the Rojo source. It records the current polish pass; it does not claim a Roblox Studio playtest.

## Design tokens

Use tokens from `ReplicatedStorage.Shared.Theme` (source: `src/shared/Theme.luau`) instead of adding new one-off values.

| Role | Token | Use |
| --- | --- | --- |
| Surfaces | `Colors.surface`, `surfaceRaised`, `surfaceInset` | Panels, floating cards, recessed controls |
| Accent | `accentPrimary`, `focus`, `selection` | Primary actions, keyboard/gamepad focus, selected map elements |
| Status | `positive`, `warning`, `danger` | Success, caution, and error feedback |
| Text | `textPrimary`, `textSecondary`, `textDisabled` | Main content, supporting labels, unavailable actions |
| Map overlays | `overlayResidential`, `overlayCommercial`, `overlayIndustrial` | Distinct, colorblind-aware zoning overlays |
| Data overlay ramp | `overlayLow`, `overlayMid`, `overlayHigh`, `overlayAlert` | Colorblind-safe blue-to-vermilion overlay scale (no red/green-only ramps) |
| Modals / scrims | `Colors.scrim` | Translucent loading and modal backdrop |
| Tool swatches | `Colors.toolTrafficLight`, `toolStopSign`, `toolRegionalGate`, `toolOfficeTower`, `toolTree`, `toolTerrain*` | Dock and toolbar accent colors |
| Spacing | `Space.xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 24, `xxl` 32 | Padding, gaps, and offsets |
| Type | `TextSize.caption` 12, `sm` 14, `md` 16, `lg` 18, `xl` 22, `title` 28, `display` 34 | Dense data through page titles |
| Corners | `Radius.sm` 6, `md` 10, `lg` 14, `pill` 999 | Controls, panels, badges |
| Strokes | `Stroke.hairline` 1, `strong` 1.5, `focus` 2 | Borders and keyboard focus |
| Elevation | `Elevation.flat`, `low`, `medium`, `high` | Border transparency/thickness levels |
| Touch | `Target.minTouch` 44 | Minimum offset size for touch controls |
| Motion | `Theme.getTween("fast"/"normal"/"slow")` | Shared motion; zero duration when reduced motion is on |

Legacy token names remain available while existing UI code is migrated. Use semantic aliases for new or edited UI.

## Components and states

`src/client/UI/Components.luau` provides consistent buttons, icon buttons, tool tiles, toggles, sliders, tabs, list rows, cards, progress bars, modals, scroll areas, panels, tooltips, and frame-built category icons.

- Buttons support idle, hover, pressed, disabled, selected, and keyboard/gamepad focus states. Use `Components.setEnabled` and `Components.setSelected` so state colors remain consistent.
- Tooltips use the control label or a tool title/cost/description. Essential tool information remains visible in the dock tile.
- Touch-enabled devices receive at least 44 px for offset-based button dimensions. Prefer authored dimensions of 44 px or larger so desktop and touch layouts stay predictable.
- Build icons from Frames and strokes where an icon image is unavailable. Do not invent Roblox asset or sound IDs. Record required art in `ASSETS_NEEDED.md`.
- Scroll areas should size their canvas from their content, ideally through `UIListLayout.AbsoluteContentSize` or `AutomaticCanvasSize`.

## Layout, safe areas, and accessibility

- Interactive ScreenGuis use `CoreUISafeInsets`. Keep controls within their safe content region and allow horizontal or vertical scrolling when content does not fit.
- `Components.responsiveScale` only scales non-touch compact desktop layouts. Touch layouts keep scale 1 and use scrolling/available-space constraints.
- Use 44 px minimum touch targets, readable text, and selected/focus shapes as well as color. Avoid rapidly flashing feedback.
- Set `Theme.setReducedMotion(true)` from the player setting. All tweens created through `Theme.getTween` honor that setting.
- Keep status colors paired with labels or glyphs; never rely on color alone.

## Screen change log

| Screen/area | Before | After |
| --- | --- | --- |
| Shared HUD and panels | Mixed legacy colors, small text, and inconsistent panel borders | Semantic colors, shared type/space/radius/stroke/elevation tokens, safe inset, constrained panels |
| Construction dock | Fixed-width dock, compressed category/tool tiles, legacy hover behavior | Viewport-width dock with horizontal category scrolling, larger tool tiles, shared interaction states, frame-built category glyphs, tool descriptions |
| Inspect and context panels | Smaller fixed controls and inconsistent panel treatment | Shared panel styling and viewport sizing; context tools use larger touch-aware tiles |
| Budget, economy, and charts | Per-panel styling and dense text hierarchy | Common theme tokens and responsive panel bounds through the shared panel helper |
| Event Center | Estimated canvas height could clip entries; smaller action targets and ad-hoc severity colors | Content-sized scrolling, shared status colors and typography, touch-aware actions |
| Settings | Dense fixed settings content | Scrollable settings body, shared button styling, read-only `v<VERSION>` label, and read-only Gamepad support summary; reduced-motion immediately suppresses tweens and value flashes |
| Credits/title menu | One-off button and card styling | Shared primary/default buttons, consistent type scale and card treatment, plain-language recovery copy |
| Notifications | Narrow fixed host, text-only severity distinction, listener not cleaned up | Viewport-aware host, severity mark plus accent, deduplication expiry, camera-listener cleanup |
| Gameplay mode bar | Fixed-size row and separate button styling | Safe-area-aware horizontal scrolling bar, shared selection/focus/pressed states |
| Inspect & Map Views (`ENABLE_HUD_LAYOUT = false`) | Flat details text and bottom map-views bar | Default-OFF Overview/Details tabs on Inspect and vertical left-rail Map Views on wide viewports (`>= 800×440`) |

## Validation record

Run from the project root. “Not run” means no result is claimed.

| Check | Result |
| --- | --- |
| `rojo build default.project.json -o CitySimulator.rbxlx` | Passed after the UI source edits and formatting pass |
| StyLua `--check` on changed UI Luau files | Passed |
| Selene on changed UI Luau files | Passed with 0 errors, 88 warnings |
| `luau-analyze` | Attempted; inconclusive because this local setup does not provide Roblox globals/types (for example `Color3`, `Instance`, and `UDim2`) |
| Roblox Studio desktop/mobile playtest | Not run |

## Five Studio checks to perform

1. **Desktop, 1280×720:** open the top bar, construction dock, inspect, budget/economy/charts, Event Center, settings, and notifications; confirm panels do not overlap and scroll content is reachable.
2. **Compact desktop, about 960×600:** use mouse and keyboard/gamepad navigation; check hover, press, disabled, selected, and visible focus states. Confirm the mode bar and dock can scroll horizontally.
3. **Phone landscape emulator:** check top and bottom safe areas, camera cutouts, category scrolling, dock tiles, event actions, and all 44 px touch targets.
4. **Phone portrait and resize:** open settings and Event Center, scroll to the end, and confirm panels remain inside the safe area without clipped controls.
5. **Tablet touch:** inspect overlay colors and status labels, check tool descriptions and empty/loading/error feedback, then enable reduced motion and confirm transitions stop animating.

## Tool help and responsive notifications

Theme.Tooltip defines a 220 px tooltip width, a 0.3 second hold threshold, and a 2.5 second display limit. Construction trays also provide a Help button. Select a tool and activate Help to read its name, configured price when available, and placement hint. The tray actions use the minimum touch target token. Toasts grow vertically with wrapped text. Balance text stays steady when the amount changes.
