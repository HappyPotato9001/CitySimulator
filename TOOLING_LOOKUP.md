# Official tool lookup (2026-11-25)

Read-only lookup completed; the user has approved installing exactly these four tools. The installer downloads only the locked official release archives, verifies each SHA-256 digest before extraction, and extracts below the repository's `tools/bin/` directory. It does not alter PATH or write outside this repository.

| Tool | Latest stable | Official source and Windows asset | SHA-256 | Proposed install command | Scope |
|---|---|---|---|---|---|
| StyLua | `2.6.0` | [Release](https://github.com/JohnnyMorganz/StyLua/releases/tag/v2.6.0) · [Windows x86-64 ZIP](https://github.com/JohnnyMorganz/StyLua/releases/download/v2.6.0/stylua-windows-x86_64.zip) | `fd13b4014e3b779c244bbc03f2c282e357f15bc526de6a6fa5ecbc447538313c` | `tools/bin/stylua/2.6.0/stylua.exe` | Repo-local; no global install. |
| Selene | `0.32.0` | [Release](https://github.com/Kampfkarren/selene/releases/tag/0.32.0) · [Windows ZIP](https://github.com/Kampfkarren/selene/releases/download/0.32.0/selene-0.32.0-windows.zip) | `c8b693de81d0ddc11490d8e1170dd98d775c2b21431144bd8286f738ef416109` | `tools/bin/selene/0.32.0/selene.exe` | Repo-local; no global install. |
| Luau (`luau-analyze`) | `0.748` | [Release](https://github.com/luau-lang/luau/releases/tag/0.748) · [Windows ZIP](https://github.com/luau-lang/luau/releases/download/0.748/luau-windows.zip) | `072b06454fb0fa5c355a6aaae361a01c4d35d120a37d0fe4fd1a880a9ffebeab` | `tools/bin/luau/0.748/luau-analyze.exe` | Repo-local; archive binaries only. |
| Lune | `0.11.1` | [Release](https://github.com/lune-org/lune/releases/tag/v0.11.1) · [Windows x86-64 ZIP](https://github.com/lune-org/lune/releases/download/v0.11.1/lune-0.11.1-windows-x86_64.zip) | `83f1dc29d9e35c494907521f2ca6561f6c204fdf6f1b06525d2e9fdd1e6b4301` | `tools/bin/lune/0.11.1/lune.exe` | Repo-local; no global install. |

The tags, asset URLs, and published archive digests were read from each official GitHub release API response. No toolchain manager was selected; direct versioned local archives are simpler and avoid an extra bootstrap dependency.

## Install and validation commands

Run from the repository root. The reviewed script checks hashes, lists archive entries and refuses extraction if it finds a script file. It does not execute downloaded content.

```powershell
./tools/install-tools.ps1
```

After installation, use the exact requested sequence: StyLua `--check` (report only), then format and commit formatting alone; Selene; Luau analyzer for shared, server, then client; Lune pure-logic self-tests; Rojo build after each logic commit. Any Selene std download request is a stop condition under the user's network limit.

## Run record

- StyLua 2.6.0 `--check src tests`: passed after formatting; no diff output.
- Selene 0.32.0 `src tests`: latest run 0 errors, 147 warnings, 0 parse errors. Three original errors were fixed in commit `f8617cb`; slot integration added two warnings and remaining warnings are unused values/style suggestions.
- Luau analyzer 0.748 was invoked on shared, server, then client. It emitted cascading unknown Roblox globals/types (`game`, `Instance`, `Enum`, etc.), unknown `script`, and unsupported instance-based `require` diagnostics because standalone CLI has no Roblox API definitions or Rojo sourcemap input. These runs are inconclusive, not a pass.
- Lune 0.11.1 `run tests/SlotStorageCore.test.luau`: 17 pure slot checks passed. The original Studio harness remains Studio-only because it requires Roblox services and `Vector3`/`HttpService`.
- Lune 0.11.1 `run tests/SlotMigrationCore.test.luau`: 14 pure migration checks passed, including v1–v4, corrupt input, occupied-slot conflict, legacy preservation, double-run, mid-copy read failure, and index-update retry.
- Rojo builds succeeded after the parse fix, Selene fixes, and slot-storage foundation.
- Latest full-source StyLua check passed; latest Rojo build passed with slot menu/session changes.

