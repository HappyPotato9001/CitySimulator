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

- Rojo 7.7.0 is installed and `rojo build` is available.
- StyLua, Selene, `luau-analyze`, and `luau-lsp` were not found on `PATH`.
- No Wally manifest or package dependency was found; Wally is not currently needed.
- No Roblox Studio MCP/tool connection was exposed in this session. Use Studio's Rojo plugin to connect to `rojo serve` when available; this workspace currently has a Rojo server listening on `127.0.0.1:34872`.
- `tests/StudioSelfTests.server.luau` was added as an opt-in Studio harness for grid and save validation; it was not run in this environment.

## Install policy

Nothing was installed, downloaded, or executed from a download. Before proposing an install, verify the current official source/version and exact commands, present them for approval, and inspect any included scripts as required by the project brief. The user must first authorize the needed network lookup.

## Approved read-only lookup

The user later authorized a read-only lookup limited to official GitHub releases. On 2026-11-25, release tags, Windows x86-64 asset URLs, and GitHub-published SHA-256 digests were checked for StyLua, Selene, Luau, and Lune. Exact details and proposed repo-local install commands are in `TOOLING_LOOKUP.md`. No archive was downloaded and no installation was performed; separate `install approved` authorization is still required.

