# Roblox publishing checklist

## Build the place file

From this folder, run:

```powershell
rojo build default.project.json -o CitySimulator.rbxlx
```

Open `CitySimulator.rbxlx` in Roblox Studio and publish it to the intended Roblox experience. Rebuild the place file after changing source files.

## Before making the experience public

1. Publish the experience to Roblox. Live Roblox servers can use DataStores; **Enable Studio Access to API Services** is only needed when Studio playtests should use cloud APIs.
2. Test saves in a separate test experience. Studio and live servers share the same DataStores when this toggle is enabled, so do not enable it on a live experience while testing.
3. Set the experience name, description, icon, thumbnail, supported devices, and max players in Creator Dashboard.
4. Test with **Start Server** and at least two clients. Confirm the first player becomes host and the second joins the shared city. When the host leaves, the host save is attempted, the shared city freezes read-only for remaining players, and a guest's separate save is never loaded over it. Rejoin in a new server to confirm the host's city loads.
5. Build roads, zones, utilities, and services; save; stop the server; start another server and verify the city restores.
6. Check server and client Output for `[Server]` / `[Client]` errors and warnings. Confirm the loading overlay clears and the HUD appears on desktop and mobile.
7. Test on a separate test experience before enabling public access. DataStore names are shared by every server in the experience, so avoid testing destructive save changes on live player data.
8. Follow the full [Phase 17 manual test checklist](PHASE17.md#studio-manual-test-checklist), including remote validation, flight controls, tutorial gating, and the growth explanation panel.

## Release limitations

- The game uses one shared city per server. The first player owns that server's saved city; it does not provide a separate city per player.
- DataStore persistence requires a published experience. Studio without API access uses an in-memory fallback that does not persist after the server stops.
- The source build can be verified with Rojo, but final multiplayer, device, and DataStore behavior must be tested in Roblox Studio.
- If the host's final save fails while leaving, the server preserves the last successful save and freezes the current session. Changes since that last save may be lost; check Save Status and server Output during the host-leave test.
