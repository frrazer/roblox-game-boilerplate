---
name: roblox-code
description: Implement or review Luau gameplay, services, controllers, networking and data in this house starter.
---

# roblox-code

Read [house integration rules](../../../docs/skills.md) first.

Read docs/architecture.md and the callers of the modules being changed. Keep Lifecycle, FeatureLoader, Packet, Replica and ProfileStore.

1. Find the feature in docs/features.md. New behaviour goes in its `Features/<Name>` folders, or in a new feature copied from the nearest one (docs/architecture.md, Features). Discovery is by folder and file name: there is no list to edit.
2. Reuse before writing: search `src/shared/Utils`, `src/client/UI`, `src/server/Services` and the features for what you need.
3. A menu is never built. Write `src/client/Features/<Name>/Page.luau` returning rows for a menu of `src/shared/Config/Menus.luau` (docs/architecture.md, Menus).
4. Put rules in a pure module and test the edge cases that matter in `tests/Features/<Name>/` (the core in `tests/`). Add the feature's entry to tools/features/features.json, and prove `pnpm run feature:removable <Name>`.

Run pnpm run check, then use MCP for engine-dependent verification. Never substitute rojo build for type checking or gameplay tests. The original Knit scaffolder is disabled; pnpm run setup prepares this template.

For validation and known upstream failure patterns, consult references/traps.md selectively, translating any Knit examples into the house architecture.
