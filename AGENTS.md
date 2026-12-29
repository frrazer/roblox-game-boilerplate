# Roblox house starter: agent router

- Read `docs/architecture.md` before changing services, controllers, networking, player data or purchases. Keep the existing Lifecycle, FeatureLoader, Packet, Replica and ProfileStore; this project does not use Knit.
- One feature, one folder name: `Features/<Name>` in `src/shared`, `src/server`, `src/client`, `tests` and `tests/e2e` holds everything it owns (config, packets, saved data, service, menu page, commands, tests). It is discovered by folder: no registry, packet list, data template or test list to edit. A feature never requires another one unless `tools/features/features.json` says so; the core never names a feature except behind a guard.
- Never build a menu: write a `Page.luau` that returns rows and attach it to an entry of `src/shared/Config/Menus.luau`. Look for the kit component, util or service that already does it (`docs/design-system.md`, `docs/architecture.md`) before writing one; a missing component goes in the kit, never in a page.
- Local files are authoritative. Rojo owns mapped code and assets. Read `docs/assets.md` before scene, lighting, UI, mesh, texture or audio work. Use MCP for observation/playtests and explicitly tracked imports, never to patch mapped scripts.
- Discover project skills in `.agents/skills`; Claude reads the same files through `.claude/skills`. Read `docs/skills.md` before executing imported tools. Load only skills relevant to the task.
- Use strict Luau for house code. Services own authoritative rules; controllers own presentation. Validate client requests and rate-limit them on the server. Keep private data in server modules.
- Follow existing naming patterns. Reuse Trove for cleanup. Put pure rules in modules that can be tested without Studio.
- Use the `pnpm run` commands, never bare `rojo`/`wally`/`stylua` from the shell: the pinned toolchain lives in `~/.rokit/bin` and a Homebrew `rojo` of another version may shadow it. Development happens on macOS; CI runs on Linux.
- Never edit generated Packages, ServerPackages, sourcemap or vendored dependencies casually. Change generated and vendored files only through their generator or pinned source (`docs/owners.md`), preserve licences and rerun checks.
- Save progress with Git. Keep secrets, LOCAL.md, generated work and machine paths out of commits. One agent writes to a Studio instance at a time.
- Use a separate test universe for persistent-data and purchase validation (docs/release.md). Run `pnpm run publish`, uploads or paid asset generation only on the owner's explicit authorization for that target.
- `docs/features.md` lists every shipped feature: files, config, Studio tests and live-only parts. Read it before touching or reusing one.
- Copy the nearest existing feature when adding one (docs/architecture.md, Features); strip the ones a game does not need with `pnpm run feature:remove <name>` (dry run first, then `pnpm run check`; list in `tools/features/features.json`). Use the Studio chat commands (`/cash`, `/reset`, `/unlock`, `/daily`, `/pass`, `/pet`) to set up test states instead of editing data or code.
- PR titles/descriptions are English. User-facing replies are concise and follow the user's language.

## Routing

The owner writes a Ticket (one player-side sentence, `GLOSSARY.md`); the orchestrator turns it into Briefs (`docs/brief-template.md`), one per worker. Load the one skill (`.agents/skills/<skill>/SKILL.md`), read only these docs plus the feature files you touch, stop at the tier.

| Task | Skill | Read | Stops at |
| --- | --- | --- | --- |
| Gameplay, service, data, networking, purchase code | roblox-code | `docs/architecture.md`, `docs/features.md` | T1; T2 if visible in the engine |
| New game from this starter, full loop plan | create-roblox-game | `docs/architecture.md`, `docs/features.md` | T1 |
| Menu content (a feature's page), menu list | roblox-code | `docs/architecture.md` (Menus) | T2 |
| HUD, UI kit component or Theme | roblox-ui | `docs/design-system.md` | T2 |
| 3D asset (prop, environment, pet body) | roblox-3d-model | `docs/assets.md`, `docs/adr/0001-3d-from-cc0-bases-not-from-scratch.md` | T0 |
| Texture or skin on a part or mesh | roblox-texture-gen | `docs/assets.md` | T0 |
| Code-driven motion (lids, doors, creatures, pets) | roblox-motion | `docs/features.md` (Animated models) | T1; T2 if visible |
| Map or level | roblox-map | `docs/assets.md` | T0; T1 for Config |
| Keyframed humanoid animation | roblox-animation | `docs/assets.md`, ADR 0001 | T0 |
| VFX | roblox-vfx | `docs/assets.md` | T1 |
| SFX, music | roblox-sfx | `docs/features.md` (Settings and sound) | T0; T1 when wiring Config |
| QA, engine proof, Tester run | roblox-qa | `docs/testing.md` | T2 (T3: integrator) |
| Orchestration, integration | roblox-build-orchestrator | `docs/owners.md`, `docs/brief-template.md` | T3 |
| Tool setup, Blender/Studio diagnosis | roblox-skills-setup | `docs/skills.md` | T0 |
| Release, publish | none | `docs/release.md` | T3 + owner authorization |

## Done tiers

Prove your tier, report the checks actually run, what stays pending and any live/device behaviour not observed, then stop. A Rojo build is not a syntax/type or gameplay test.

| Tier | Change | Done when |
| --- | --- | --- |
| T0 | Docs only, or `assets/source/**` | The brief's own check; nothing else |
| T1 | Pure rules, config, scripts, Lune tests; nothing visible in the engine | `pnpm run check` green; a pure-rule change has a headless Lune test under `tests/`, not a Studio scenario |
| T2 | UI, gameplay, anything visible in the engine; every new feature has its scenario | T1 + `pnpm run studio:test --affected` (the core scenarios in `qa/core-scenarios.json` plus the ids your diff touches, mapped by `qa/affected.json`; `--only <id>,<id>` to choose by hand), captures inspected. Seat unavailable: stop at T1, report "T2 pending: <ids>" |
| T3 | Integrating a batch (integrator only, once per batch) | Full `pnpm run studio:test` + `pnpm run gate` green (`docs/testing.md`, Gate) |

## Working rules

- **Branches and PRs.** One short branch per task from an up-to-date `master`, then a small PR: CI `check` green, merge, delete the branch, pull. Merge often: two open branches never edit the same files.
- **Worktrees.** One per task that runs in parallel with another; otherwise work in the main folder. Subagents of one task share its checkout on disjoint paths, without a worktree each. Each is a full copy of the assets (337 forgotten ones once held over 100 GB): commit or bring back anything worth keeping, then remove it (`git worktree remove <path>`) as soon as its branch is merged, before reporting the task done.
- Forgotten worktrees are removed by themselves (`scripts/worktrees.mjs`, run by the Git hooks; `pnpm run worktrees:clean --dry-run` to see): after a day idle once merged, a week otherwise. Uncommitted work keeps one; Git-ignored files do not, so never leave the only copy of something there.
- Edit only the paths your brief names; send any other needed change to the integrator (`docs/owners.md`). Every delegated task gets a brief from `docs/brief-template.md`.
- Workers never run the full scenario suite, the gate or a baseline update; workers never push. The integrator pushes the branch and opens its PR after each green batch.
- Stop and report what you tried, the output and the smallest yes/no question for the owner after 2 failed attempts at the same check, on conflicting rules, or when a needed seat, login or owner action is missing. At most 2 capture→edit rounds per task unless the brief gives more.
- Never relax a check, baseline or allowlist to finish. A visual diff from an intended change is reported as "baseline pending owner review: <capture path>", not a reason to iterate.
- A Locked screen's references and the Theme change only on an owner Ticket that reopens them (`docs/testing.md`, Locked screens): a locked diff fails the run unless `--ticket` names a Ticket with `Reopens: <screen>`, `--update-baselines` refuses locked screens, and a Theme change reopens them all until the owner re-approves. The UI contract scan runs in `pnpm run check` (`pnpm run ui:check`, every client file); fix the code or ask the integrator to extend the kit, never add an exception.
- The Tester for a part is never the agent that built it, and gets only the Ticket and the game.
- Every commit runs `check` through `.githooks/pre-commit` (enabled by `pnpm run setup`; it calls `node scripts/project.mjs check` directly, the one allowed exception to `pnpm run`).

## Agent skills

### Issue tracker

Local markdown under `tickets/`, committed. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five roles. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: root `GLOSSARY.md` + `docs/adr/`. See `docs/agents/domain.md`.
