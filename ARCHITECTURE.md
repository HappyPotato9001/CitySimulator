# Architecture overview

```mermaid
flowchart TD
    Client[StarterPlayerScripts.Client\nUI and input controllers] <-->|RemoteFunctions / RemoteEvents| Remotes[ReplicatedStorage.Shared.Remotes]
    Client --> Shared[Shared config, types, validation, grid utilities]
    Remotes --> Bootstrap[ServerScriptService.Server bootstrap]
    Bootstrap --> Services[Server services\nmap, grid, economy, simulation, construction]
    Services --> Shared
    Services --> World[Workspace city instances]
    Services --> Save[SaveDataService]
    Save --> DS[(DataStore\nowner key + session lock)]
    Text[TextFilteringService\nRoblox TextService] --> Bootstrap
    Text --> Save
```

The client sends intent through typed remotes. The server applies rate limits, payload validation, ownership/build permission checks, and domain rules before mutating authoritative state. `SaveDataService` owns the host city save and session lock; current schema is v4. World visuals and derived simulation state are rebuilt from saved data where applicable. Player-authored city, district, and transit route names are filtered by Roblox `TextService` before persistence or broadcast.

See `REMOTE_AUDIT.md` for the static inbound-remote inventory and remaining Studio verification.

