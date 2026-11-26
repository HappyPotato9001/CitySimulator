# Reference notes

These references inform layout, information hierarchy, and interaction patterns only. They are not game assets. Do not copy, trace, upload, or embed reference art in the Roblox experience. Game UI must use Roblox-native Frame shapes and live text; image slots stay empty unless a verified, licensed asset is supplied.

## User-provided screenshots

| Reference | What it shows | Features informed |
|---|---|---|
| [`ui/refs/main_hud.png`](../ui/refs/main_hud.png) (3840×2160; normalized to 1920×1080 for measurements) | Wide city-management view; left tool rail and population/info panel, a centered bottom construction dock, and a separate bottom simulation/status strip. The open population panel contains a metric list, age chart, and overlay legend. | Primary HUD layout, panel proportions, tool grouping, selected state, bottom status hierarchy, overlay legend, subdued blue-gray UI over a bright world. |
| [`ui/refs/inspect.png`](../ui/refs/inspect.png) (1280×718) | Street-level building selection; a narrow resident list at far left and a wider building inspector beside it. Inspector shows building identity, zone/level, resident/economic metrics, and visual customization controls. | Building/citizen inspection hierarchy, two-column selection context, live values, tab-like sections and customization controls. |
| [`ui/refs/menu.png`](../ui/refs/menu.png) (347×175) | Small 16:9 crop of a title/menu screen: centered mark/title over a city image, a vertical menu, and a selected item detail card. | Startup/menu information hierarchy only. The reference mark, title, menu art, and branding must not be copied. |
| [`ui/refs/scene.png`](../ui/refs/scene.png) (287×180) | Small, low-resolution city overview with a dark management panel and tools over an isometric scene. | Secondary confirmation of the compact overlay-on-world composition. Its limited resolution is not used for pixel measurements. |
| User's attached full-width population overlay screenshot | Snowy city viewed from above; large translucent left population panel with demographic metrics, ring chart and two overlay legends; slim icon rail and two-tier lower HUD. | Panel structure and color-coded information views. Measurements use the repository copy `main_hud.png` where available. |
| User's attached building inspection screenshot | Road-facing mid-rise buildings; a people list and adjacent building details/customization panel on the left. | Inspection dimensions and content density. Repository copy is `inspect.png`. |

## Official reference material

| Reference | Relevant evidence | Features informed |
|---|---|---|
| [Official road tools feature page](https://www.paradoxinteractive.com/games/cities-skylines-ii/features/road-tools) | Describes road categories and options, snapping/guides, grid placement, canceling a placement, intersections, elevation, and transit/pedestrian road variants. | Road panel, preview/readout, snapping/error feedback, and future tool extensibility. |
| [Official traffic AI feature page](https://www.paradoxinteractive.com/games/cities-skylines-ii/features/traffic-ai) | Describes route choices and lane use in relation to time, comfort, money, and behavior. | Traffic/transit information hierarchy and readable traffic feedback; it does not justify fabricating traffic data. |
| [Official City Corner UI/environment update](https://www.paradoxinteractive.com/games/cities-skylines-ii/news/the-road-so-far) | Describes ongoing UI refinement, adjustability, environment/terrain/lighting work, and performance attention. Includes an old/new UI comparison image. | Adjustable panel behavior, clear grouping, world/UI balance, and performance-aware visual detail. |
| [Official camera and photo mode feature page](https://www.paradoxinteractive.com/games/cities-skylines-ii/features/cinematic-camera-photo-mode) | Shows camera, lens, color, weather, and environment controls separated into tabs, with tooltips and user-adjustable settings. | Camera/settings panel organization and camera control expectations. |
| [Official remastered feature page](https://www.paradoxinteractive.com/games/cities-skylines/cities-skylines-remastered) | Describes precision placement, distance indicators, updated snapping, time/weather/environment controls, local traffic, districts, and policies. | Placement feedback, environment controls, districts, and city-management panel coverage. |

## Evidence gaps

- The provided screenshots do not show a full road option picker, zone-density palette, budget/economy window, complete traffic-line editor, or tree/terrain tool state. Their exact layout and colors are therefore not measured; preserve CitySimulator's existing real controls and use restrained judgment until a matching screenshot is supplied.
- Official pages above are written feature descriptions, not complete pixel specifications. Pixel dimensions below are measurements from the user's images; interaction details attributed to official pages are identified as behavior-level evidence.
- No live Roblox Studio screenshot or Studio playtest was available during reference collection. Current-project comparisons describe source-defined UI, not a claimed runtime capture.

## Asset and branding boundary

The supplied screenshots and official pages are research references only. Do not put the reference screenshots, source-game logos, names, fonts, icons, sounds, or other original artwork into the Roblox place. In-game icons must be simple native GUI geometry; no emoji, unverified image IDs, or invented SoundIds. Keep the existing CitySimulator title and data vocabulary, and use only Roblox-provided fonts.
