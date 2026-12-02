# Assets needed for release

The current build uses procedural Parts, Roblox built-in materials/fonts, and Frame/TextLabel UI. No external artwork or audio is required for the place to start.

## Optional creator-supplied assets

| Asset | Use | Config slot / fallback |
|---|---|---|
| Original game icon and thumbnails | Roblox experience listing | Procedural drafts (`release/icon.png`, `release/thumbnail.png`) and art/trailer briefs in [release/LISTING.md](release/LISTING.md); replace/finalize via Creator Dashboard without embedding unapproved IDs. |
| Original wordmark / logo | Title menu and listing | Build from text and Frames until a licensed original asset is supplied. |
| UI interaction sounds | Button, placement, and save feedback | No SoundIds are configured; remain silent when empty. |
| Ambient city audio | Optional city ambience | No SoundIds are configured; remain silent when empty. |
| Building/vehicle mesh packs | Higher visual variety | Not used. Requires creator-supplied/licensed models and a separate performance review before integration. |

Use original or licensed names, logos, art, audio, and models. Do not add third-party game branding or extracted assets. Choose an original product name and art direction before public release.

## First-city feedback audio

Choose original or properly licensed short clips for interface click, placement, bulldoze, milestone, and alert. The slots in `FeedbackSounds.luau` are empty. Check relative gain and mobile playback before adding any IDs.

## Asset handoff

The original listing icon and cover are in release/. Capture gameplay screenshots from the approved private build and keep a record of authorship or license for each uploaded icon, thumbnail and audio clip. Empty sound slots remain silent. Category icons currently use Frames or glyphs.

## Building kit assets

The pilot uses original Parts and built-in materials. Optional future meshes require approval for each asset and a record of the source, author, license and permitted Roblox use.

## Single-cell entrance pilot

ENABLE_PILOT_ENTRANCES defaults off. The pilot reuses existing Parts and materials for residential, shop and office entrances. Studio appearance, frame time and entry checks are Not run. See WALKIN_BUILDINGS_DESIGN.md for the scale decision.
