# Official tool lookup (2026-11-25)

Read-only lookup completed. No archives were downloaded, no tools installed, and no downloaded scripts were run. The proposal below is for this Windows x86-64 workspace and requires a separate **install approved** message. Commands use GitHub CLI to fetch only official release archives, verify the published SHA-256 digest, and extract below the repository's `.tools/` directory. They do not alter PATH or write outside this repository. Add `.tools/` to `.gitignore` only as part of the approved install change.

| Tool | Latest stable | Official source and Windows asset | SHA-256 | Proposed install command | Scope |
|---|---|---|---|---|---|
| StyLua | `2.6.0` | [Release](https://github.com/JohnnyMorganz/StyLua/releases/tag/v2.6.0) · [Windows x86-64 ZIP](https://github.com/JohnnyMorganz/StyLua/releases/download/v2.6.0/stylua-windows-x86_64.zip) | `fd13b4014e3b779c244bbc03f2c282e357f15bc526de6a6fa5ecbc447538313c` | Hash-checked commands below. | Repo-local `.tools/stylua/2.6.0`; no global install. |
| Selene | `0.32.0` | [Release](https://github.com/Kampfkarren/selene/releases/tag/0.32.0) · [Windows ZIP](https://github.com/Kampfkarren/selene/releases/download/0.32.0/selene-0.32.0-windows.zip) | `c8b693de81d0ddc11490d8e1170dd98d775c2b21431144bd8286f738ef416109` | Hash-checked commands below. | Repo-local `.tools/selene/0.32.0`; no global install. |
| Luau (`luau-analyze`) | `0.748` | [Release](https://github.com/luau-lang/luau/releases/tag/0.748) · [Windows ZIP](https://github.com/luau-lang/luau/releases/download/0.748/luau-windows.zip) | `072b06454fb0fa5c355a6aaae361a01c4d35d120a37d0fe4fd1a880a9ffebeab` | Hash-checked commands below. | Repo-local `.tools/luau/0.748`; archive contains analyzer/runtime binaries. |
| Lune | `0.11.1` | [Release](https://github.com/lune-org/lune/releases/tag/v0.11.1) · [Windows x86-64 ZIP](https://github.com/lune-org/lune/releases/download/v0.11.1/lune-0.11.1-windows-x86_64.zip) | `83f1dc29d9e35c494907521f2ca6561f6c204fdf6f1b06525d2e9fdd1e6b4301` | Hash-checked commands below. | Repo-local `.tools/lune/0.11.1`; no global install. |

The tags, asset URLs, and published archive digests were read from each official GitHub release API response. No toolchain manager was selected; direct versioned local archives are simpler and avoid an extra bootstrap dependency.

## Proposed PowerShell install commands (not executed)

Run from the repository root only after explicit install approval. Download each archive into `.tools/downloads`, verify its digest, and list its contents with `tar -tf <archive>` before extraction. Inspect any script entry before deciding whether it may be run; these release archives are expected to contain tool binaries. Extract only after reviewing the archive contents. No downloaded script is part of the proposed install.

```powershell
New-Item -ItemType Directory -Force -Path .tools/downloads | Out-Null

gh release download v2.6.0 --repo JohnnyMorganz/StyLua --pattern stylua-windows-x86_64.zip --dir .tools/downloads
$archive = '.tools/downloads/stylua-windows-x86_64.zip'
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne 'fd13b4014e3b779c244bbc03f2c282e357f15bc526de6a6fa5ecbc447538313c') { throw 'StyLua digest mismatch' }
Expand-Archive -LiteralPath $archive -DestinationPath .tools/stylua/2.6.0 -Force

gh release download 0.32.0 --repo Kampfkarren/selene --pattern selene-0.32.0-windows.zip --dir .tools/downloads
$archive = '.tools/downloads/selene-0.32.0-windows.zip'
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne 'c8b693de81d0ddc11490d8e1170dd98d775c2b21431144bd8286f738ef416109') { throw 'Selene digest mismatch' }
Expand-Archive -LiteralPath $archive -DestinationPath .tools/selene/0.32.0 -Force

gh release download 0.748 --repo luau-lang/luau --pattern luau-windows.zip --dir .tools/downloads
$archive = '.tools/downloads/luau-windows.zip'
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne '072b06454fb0fa5c355a6aaae361a01c4d35d120a37d0fe4fd1a880a9ffebeab') { throw 'Luau digest mismatch' }
Expand-Archive -LiteralPath $archive -DestinationPath .tools/luau/0.748 -Force

gh release download v0.11.1 --repo lune-org/lune --pattern lune-0.11.1-windows-x86_64.zip --dir .tools/downloads
$archive = '.tools/downloads/lune-0.11.1-windows-x86_64.zip'
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne '83f1dc29d9e35c494907521f2ca6561f6c204fdf6f1b06525d2e9fdd1e6b4301') { throw 'Lune digest mismatch' }
Expand-Archive -LiteralPath $archive -DestinationPath .tools/lune/0.11.1 -Force
```

As part of the approved installation, add `.tools/` to `.gitignore`; keep the executables local and uncommitted. These commands have not been run.

