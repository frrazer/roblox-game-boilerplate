# Owners

A worker edits only the paths its brief names. Any other change it needs (a signature, a packet, a saved key, a registry line) goes to the integrator in its report with callers and reason; it is not edited. First matching row wins.

| Path | Who edits | Notes |
| --- | --- | --- |
| `src/server/Registry.luau`, `src/client/Registry.luau`, `src/server/Bootstrap.server.luau`, `src/client/Bootstrap.client.luau` | Integrator only | System registration and start order; typed cross-system calls |
| `src/shared/Lifecycle.luau`, `src/shared/Packets.luau` | Integrator only | Framework and network contract |
| `src/shared/Packet/**`, `vendor/**` | Integrator only | Vendored (Packet, Replica): update the pinned source intentionally, keep licences |
| `src/server/Data/**`, `src/server/Services/DataService.luau` | Integrator only | Saved-key template, sessions, public/private split; never reject old saves |
| `src/client/Controllers/UIController/{init,Types,DeviceScale,Find,Effects}.luau` | Integrator only | Screen context, registry and shared screen helpers |
| `src/shared/Config/GameConfig.luau`, `assets/localization/Strings.csv` | Worker on a brief that names its section or keys | Shared by many features: one writer per batch |
| `scripts/**`, `tests/run.luau`, `tests/lib/**` | Integrator only | CLI, test runner and headless harness |
| `package.json`, `pnpm-lock.yaml`, `default.project.json`, `wally.toml`, `wally.lock`, `rokit.toml`, `places.json`, `.mcp.json`, `.luaurc`, `.stylua.toml`, `.styluaignore`, `requirements-art.lock` | Integrator only | Commands, toolchain, Rojo tree, publish targets |
| `.github/**` and `.githooks/**` | Integrator only | CI; the pre-commit hook runs the `check` script |
| `AGENTS.md`, `CLAUDE.md`, `GLOSSARY.md`, `docs/owners.md`, `docs/brief-template.md`, `docs/skills.md`, `docs/agents/**`, `docs/adr/**`, `.agents/skills/**`, `.claude/agents/**` | Integrator only | Agent instructions and domain language |
| `docs/features.md`, `docs/architecture.md` (Example features tables) | Integrator only | Catalogs; a worker sends its new entry or row in its report |
| `tickets/**` | Orchestrator | The owner's Tickets and their slices; a worker reports, it does not edit status |
| `assets/catalog.json`, `THIRD_PARTY.md`, `licenses/**` | Integrator only | Upload ids, provenance and licences |
| `Packages/**`, `ServerPackages/**`, `DevPackages/**`, `sourcemap.json`, `globalTypes.d.luau` | Generated: never by hand | `pnpm run setup` (sourcemap also by `pnpm run check`) |
| `build/**` | Generated: never by hand | `pnpm run build` |
| `src/shared/Config/UiImages.luau`, `src/first/LoadingImages.luau`, `assets/ui/*.model.json`, `assets/world/Leaderboard.model.json` | Generated: never by hand | `.venv/bin/python assets/source/ui/shop/build_ui.py` |
| `assets/source/ui/shop/build_ui.py` | The one UI layout writer a brief names | Shared by every window |
| `qa/runs/**` | Generated: never by hand, never committed | `pnpm run studio:test` reports and captures (gitignored) |
| `qa/**` (core scenario list, console allowlist, baselines, perf budget, Locked screen references) | Integrator, after inspected diffs and owner yes | Workers report "baseline pending owner review"; a Locked screen reopens only on an owner Ticket; an allowlist pattern needs its `why` |
| `tests/e2e/_harness.luau` | Integrator only | Prepended to every scenario step by `scripts/studio-test.mjs` |
| `tests/e2e/<id>.luau` | Worker on a brief that names the scenario id | One scenario per file; a new feature adds its own |
| `src/shared/Platformer/**`, `src/server/Services/PlatformerService/**`, `src/client/Controllers/PlatformerController.luau`, `tests/platformer*.luau` | Worker on a platformer brief that names them | Optional genre module: the core never requires it; keep `pnpm run platformer:removable` green |
| `tools/platformer/**` | Integrator, or a platformer brief that names it | `level:prove` offline check and Plans |
| `tools/features/**` | Integrator; a feature brief edits its own entry and `-- feature:` blocks | The removal list (`features.json`), `feature:remove`/`feature:removable` and its completeness tests; a new file or shared-file block joins it in the same change |
| `tools/validation/**`, `qa/rounds/*/{round,answers}.json` | Integrator (orchestrator publishes rounds) | Owner validation page generator and read-back; a screen is approved only when every device capture is a yes (`docs/validation.md`) |
| `src/server/Services/<System>.luau`, `src/server/Services/<System>/**`, `src/client/Controllers/<Name>.luau`, `src/client/Controllers/UIController/Screens/<Name>.luau` | Worker on a brief that names it | Shared API changes go to the integrator |
| `src/server/Components/<Name>.luau`, `src/client/Components/<Name>.luau`, `src/server/Config/<Feature>.luau`, `src/shared/Config/<Feature>.luau`, `src/shared/Utils/<Helper>.luau`, `tests/<suite>.luau` | Worker on a brief that names it | |
| `src/first/Loading.client.luau` | Worker on a brief that names it | Runs before StarterGui replicates |
| `assets/source/<family>/<Id>/**`, `assets/world/<Model>.model.json` | Worker on a brief that names it | One job directory per worker |

Live resources are not paths: one Studio writer, one GUI Blender seat, one GPU job at a time. The integrator names the holder.
