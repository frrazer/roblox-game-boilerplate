# Owners

A worker edits only the paths its brief names. Any other change it needs (a signature, a packet, a saved key, a registry line) goes to the integrator in its report with callers and reason; it is not edited. First matching row wins.

| Path | Who edits | Notes |
| --- | --- | --- |
| `src/shared/FeatureLoader.luau`, `src/server/Registry.luau`, `src/client/Registry.luau`, `src/server/Bootstrap.server.luau`, `src/client/Bootstrap.client.luau` | Integrator only | Core systems, feature discovery and start order: a feature never needs an edit here |
| `src/shared/Lifecycle.luau`, `src/shared/Packets.luau` | Integrator only | Framework and the core's packets; a feature's packets are in its own `Packets.luau` |
| `src/shared/Packet/**`, `vendor/**` | Integrator only | Vendored (Packet, Replica): update the pinned source intentionally, keep licences |
| `src/server/Data/**`, `src/server/Services/DataService.luau` | Integrator only | Core saved keys, sessions, public/private split; never reject old saves. A feature's saved keys are in its own `Data.luau` |
| `src/client/Controllers/UIController/{init,Menu,Types}.luau`, `src/client/UI/**` | Integrator only | The menu engine, the page contract and the kit; `Theme.luau` only on an owner Ticket |
| `src/shared/Config/{GameConfig,Menus,Sounds}.luau`, `assets/localization/Strings.csv` | Worker on a brief that names its section or keys | Shared by many features: one writer per batch |
| `scripts/**`, `tests/run.luau`, `tests/lib/**` | Integrator only | CLI, test runner and headless harness |
| `package.json`, `pnpm-lock.yaml`, `default.project.json`, `wally.toml`, `wally.lock`, `rokit.toml`, `places.json`, `.mcp.json`, `.luaurc`, `.stylua.toml`, `.styluaignore`, `requirements-art.lock` | Integrator only | Commands, toolchain, Rojo tree, publish targets |
| `.github/**` and `.githooks/**` | Integrator only | CI; the pre-commit hook runs the `check` script |
| `AGENTS.md`, `CLAUDE.md`, `GLOSSARY.md`, `docs/owners.md`, `docs/brief-template.md`, `docs/skills.md`, `docs/agents/**`, `docs/adr/**`, `.agents/skills/**`, `.claude/agents/**` | Integrator only | Agent instructions and domain language |
| `docs/features.md`, `docs/architecture.md` | Integrator only | Catalogs; a worker sends its new entry or row in its report |
| `tickets/**` | Orchestrator | The owner's Tickets and their slices; a worker reports, it does not edit status |
| `assets/catalog.json`, `THIRD_PARTY.md`, `licenses/**` | Integrator only | Upload ids, provenance and licences |
| `Packages/**`, `ServerPackages/**`, `DevPackages/**`, `sourcemap.json`, `globalTypes.d.luau` | Generated: never by hand | `pnpm run setup` (sourcemap also by `pnpm run check`) |
| `build/**` | Generated: never by hand | `pnpm run build` |
| `src/first/LoadingImages.luau`, `assets/world/Leaderboard.model.json` | Generated: never by hand | `.venv/bin/python assets/source/ui/shop/build_ui.py` |
| `assets/source/ui/shop/build_ui.py` | Worker on a brief that names it | Loading screen images and the world board |
| `qa/runs/**` | Generated: never by hand, never committed | `pnpm run studio:test` reports and captures (gitignored) |
| `qa/**` (core scenario list, console allowlist, baselines, perf budget, Locked screen references) | Integrator, after inspected diffs and owner yes | Workers report "baseline pending owner review"; a Locked screen reopens only on an owner Ticket; an allowlist pattern needs its `why` |
| `tests/e2e/_harness.luau` | Integrator only | Prepended to every scenario step by `scripts/studio-test.mjs`, then the feature's own `tests/e2e/<Name>/_harness.luau` when it has one |
| `tests/e2e/<id>.luau` (core), `tests/e2e/<Name>/<id>.luau` (feature) | Worker on a brief that names the scenario id | One scenario per file; a new feature adds its own |
| `src/{shared,server,client}/Features/<Name>/**`, `tests/Features/<Name>/**`, `tests/e2e/<Name>/**`, `docs/features/<name>.md` | Worker on a brief that names the feature | One feature, one owner: everything it needs is in these folders. Another feature's folder or a core file goes to the integrator. Keep `pnpm run feature:removable <Name>` green |
| `tools/platformer/**` | Integrator, or a platformer brief that names it | `level:prove` offline check and Plans |
| `tools/features/**` | Integrator; a feature brief edits its own `features.json` entry | What removal cannot read from the folders: `requires`, `files`, `scripts`, `liveOnly`. Its tests fail when the list and the folders disagree |
| `tools/validation/**`, `qa/rounds/*/{round,answers}.json` | Integrator (orchestrator publishes rounds) | Owner validation page generator and read-back; a screen is approved only when every device capture is a yes (`docs/validation.md`) |
| `src/server/Services/<System>.luau`, `src/server/Services/<System>/**`, `src/client/Controllers/<Name>.luau`, `src/client/Controllers/UIController/Screens/<Name>.luau` | Worker on a brief that names it | Core only; a new system belongs in a feature folder. Shared API changes go to the integrator |
| `src/server/Components/<Name>.luau`, `src/client/Components/<Name>.luau`, `src/shared/Utils/<Helper>.luau`, `tests/<suite>.luau` | Worker on a brief that names it | |
| `src/first/Loading.client.luau` | Worker on a brief that names it | Runs before StarterGui replicates |
| `assets/source/<family>/<Id>/**`, `assets/world/<Model>.model.json` | Worker on a brief that names it | One job directory per worker |

Live resources are not paths: one Studio writer, one GUI Blender seat, one GPU job at a time. The integrator names the holder.
