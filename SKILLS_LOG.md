# Skills and tooling review

## Skills considered

| Skill area | Finding | Decision |
|---|---|---|
| Roblox/Luau engineering | No Roblox/Luau-specific skill was present in the available local skill catalog. | Added the project-specific `skills/citysim-roblox/SKILL.md`. |
| Code review, refactoring, testing, security, release/changelog | No applicable skill was present in the available local skill catalog. | Followed the supplied project brief and added repo guidance/checklists. |
| UI/UX or frontend review | No applicable UI review skill was present in the available local skill catalog. | Manual review checklist is recorded in `CONTRIBUTING.md`; Studio/device review remains unrun. |
| `skill-installer` | Read the locally installed installer instructions. They identify the official curated repository and describe network-backed install/list operations. | No listing/install request was made because the user prohibits network access and script execution without approval. |
| `openai-docs` | Read the locally installed docs instructions. It directs current Codex behavior questions to official online docs. | No network lookup was made under the same restriction. |

## Tooling available in this environment

- Rojo 7.7.0 (`rojo build`), Git, and repo-local checksum-verified binaries under `.tools/` (`stylua.exe` 2.6.0, `selene.exe` 0.32.0 + `roblox.yml`, `luau-analyze.exe` 0.748, `lune.exe` 0.11.1) are installed and verified for offline builds, linting, formatting, and pure-logic Lune tests (`tests/*.test.luau`).
- No Wally manifest or third-party package dependency is used.
- No Roblox Studio MCP/runtime session was executed here; Studio runtime, DataStore, MicroProfiler, touch, and gamepad verification remain **Not run**.
- `tests/StudioSelfTests.server.luau`, `tests/StudioSaveSizeHarness.server.luau`, and `src/server/Services/StudioPerfHarness.luau` (`RunService:IsStudio()`) cover Studio-only checks without touching saves.

## Install policy

Nothing was installed, downloaded, or executed from a download. Before proposing an install, verify the current official source/version and exact commands, present them for approval, and inspect any included scripts as required by the project brief. The user must first authorize the needed network lookup.

## Approved read-only lookup

The user later authorized a read-only lookup limited to official GitHub releases. On 2026-11-25, release tags, Windows x86-64 asset URLs, and GitHub-published SHA-256 digests were checked for StyLua, Selene, Luau, and Lune. Exact details and proposed repo-local install commands are in `TOOLING_LOOKUP.md`. No archive was downloaded and no installation was performed; separate `install approved` authorization is still required.

