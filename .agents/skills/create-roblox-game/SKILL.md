---
name: create-roblox-game
description: Start a Roblox game or plan and implement a complete gameplay loop using the current local house starter.
---

# create-roblox-game

Read [house integration rules](../../../docs/skills.md) first.

1. Read AGENTS.md, docs/architecture.md and docs/assets.md. Run pnpm run doctor; if dependencies are missing, use pnpm run setup. Work in the current checkout; creating a new repository is a separate user request.
2. Capture the requested concept, core loop, target devices, visual references and acceptance criteria in docs/game-design.md. For vague requests choose a small playable vertical slice and state assumptions. Avoid implementing speculative systems.
3. Strip the starter features the game does not need, before writing any gameplay. List them from tools/features/features.json (each entry's `title`; docs/features.md has the details) and ask the user which to keep; for a vague request, propose a keep list from the concept and state it. Removing a feature also removes the features that `require` it, and the dry run names them.
   - `pnpm run feature:remove <name>... --dry-run`: show the deletes, edits and cascade; confirm them with the user.
   - `pnpm run feature:remove <name>...`, then `pnpm run check`. Both must pass. On a failure, stop and report it; never hand-patch around the list.
   - Edit the docs the command names by hand. Record the kept and removed features in docs/game-design.md.
4. Set the game's menus in src/shared/Config/Menus.luau; new gameplay is new `Features/<Name>` folders whose pages fill them (docs/architecture.md, Features and Menus). Use roblox-code for gameplay and menu pages, roblox-map for layout, roblox-ui for kit components and icons, roblox-3d-model/roblox-texture-gen for art, roblox-animation, roblox-vfx and roblox-sfx when needed. Load each skill only for its stage. Skills must retain the house architecture.
5. Produce sources locally and document assets/catalog.json. Verify each stage before integrating. Use one Studio writer. Delegation is optional and must be authorized; use roblox-build-orchestrator when parallel work is requested.
6. Run pnpm run check; playtest the exact Studio window via the available MCP. Inspect logs, reset/death, core progression and screenshots. Use multiplayer/device tests when relevant. Stop Play after tests.
7. Report files, the removed features, playable behavior, actual checks, unresolved issues and asset/save limitations. Publishing and paid generation are outside automatic build scope.

Upstream reference plans under references/ may inspire design, but their scaffold, path and networking assumptions do not apply to this template.
