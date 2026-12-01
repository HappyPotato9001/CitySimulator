# Assets needed for release

The current build uses procedural Parts, Roblox built-in materials/fonts, and Frame/TextLabel UI. No external artwork or audio is required for the place to start.

## Optional creator-supplied assets

| Asset | Use | Config slot / fallback |
|---|---|---|
| Original game icon and thumbnails | Roblox experience listing | Create and upload through Creator Dashboard; no asset IDs are embedded in source. |
| Original wordmark / logo | Title menu and listing | Build from text and Frames until a licensed original asset is supplied. |
| UI interaction sounds | Button, placement, and save feedback | No SoundIds are configured; remain silent when empty. |
| Ambient city audio | Optional city ambience | No SoundIds are configured; remain silent when empty. |
| Building/vehicle mesh packs | Higher visual variety | Not used. Requires creator-supplied/licensed models and a separate performance review before integration. |

Use original or licensed names, logos, art, audio, and models. Do not add third-party game branding or extracted assets. Choose an original product name and art direction before public release.

## First-city feedback audio

Choose original or properly licensed short clips for interface click, placement, bulldoze, milestone, and alert. The slots in `FeedbackSounds.luau` are empty. Check relative gain and mobile playback before adding any IDs.
