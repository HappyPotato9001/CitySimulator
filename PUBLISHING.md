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
4. Test with **Start Server** and at least two clients. Confirm the first player becomes host, the second joins the shared city, and the city remains playable after the host leaves.
5. Build roads, zones, utilities, and services; save; stop the server; start another server and verify the city restores.
6. Check server and client Output for `[Server]` / `[Client]` errors and warnings. Confirm the loading overlay clears and the HUD appears on desktop and mobile.
7. Test on a separate test experience before enabling public access. DataStore names are shared by every server in the experience, so avoid testing destructive save changes on live player data.

## Release limitations

- The game uses one shared city per server. The first player owns that server's saved city; it does not provide a separate city per player.
- DataStore persistence requires a published experience. Studio without API access uses an in-memory fallback that does not persist after the server stops.
- The source build can be verified with Rojo, but final multiplayer, device, and DataStore behavior must be tested in Roblox Studio.
