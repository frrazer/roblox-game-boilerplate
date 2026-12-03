---
name: roblox-qa
description: Use when proving engine behaviour for T2/T3 work (AGENTS.md tiers) - add or update a tests/e2e scenario, run scenarios in the owner's open Studio with pnpm run studio:test, hold the Studio seat, and read the run report and captures.
---

# roblox-qa

One agent drives Studio at a time, through the Studio seat; the others write scenarios and source only. Never start a Studio process, never run the Studio CLI or `RunScript`, never steal a seat, never kill a running `studio:test`.

Lune tests cannot see engine-only regressions (layout, replication, a stale Rojo session, duplicate scripts). Every new feature (T2+) has at least one end-to-end scenario; a pure-rule change needs a headless Lune test under `tests/` instead. Which proof a task needs: the tier table in [AGENTS.md](../../../AGENTS.md).

## Add a scenario

1. Create `tests/e2e/<id>.luau` (copy `boot-to-menu.luau`). Directives:
   - `--@ scenario <id>` (first line, same id as the file name), `--@ fresh` (restart Play first), `--@ leaves` (a step disconnects the player, e.g. `player:Kick()` to reach `PlayerRemoving`: the runner stops Play after the scenario so the next one starts clean; put the leaving step last).
   - `--@ step <Edit|Server|Client> <label>`, followed by one `do ... end` block run in that datamodel. `error`/`H.check` fails the scenario; the returned value lands in the report. The block keeps the file valid Luau for StyLua.
   - `--@ capture <name>`: screenshot saved as `qa/runs/<run>/<id>-<name>.png` and listed in the report. Not compared yet: baselines and Locked screens arrive in tickets 04 and 06. Look at every capture yourself.
   Any other directive (`--@ device`, ...) fails the parse until its ticket lands.
2. Use the harness `H` (`tests/e2e/_harness.luau`): `H.waitFor`, `H.check`, `H.player`, `H.character`, `H.shown`, `H.log`, `H.config`, `H.holdCamera`. Step code runs in plugin context: required game modules are fresh copies, so require only pure config/rules. Set up test states with the Studio chat commands (`docs/features.md`), never by editing data or code.
3. Assert on real engine state: instances, `AbsolutePosition`, attributes, console. The runner fails a scenario on any server or client error/warning logged since it began that is not in `qa/console-allow.json`; add a pattern only for an unpublished-Studio limitation, with its reason in `why`.
4. A fast scenario that guards something every change can break may join `qa/core-scenarios.json` (integrator decision).

## Run and read

- Preconditions (the owner's, not the agent's): Studio open and logged in on roblox-starter (`build/starter.rbxlx`), Rojo connected to this checkout, in Edit mode. Steps: [docs/testing.md](../../../docs/testing.md#automated-studio-scenarios).
- `pnpm run studio:test --only <id>,<id>` is a worker's T2 proof; a bare `pnpm run studio:test` (every scenario) is the integrator's T3 step. `--studio <name>` picks the window when several places are connected.
- The run refuses, without changing Studio, when: no `RobloxStudio` process runs, no or several places are connected, the place is an auto-recovery copy, the place is not in Edit (it never stops a Play it did not start), or the sync proof fails.
- Sync proof (`scripts/qa-sync.mjs`) before any Play: every Rojo-mapped script from `rojo sourcemap` is FNV-hashed on disk and read back from Studio's Edit datamodel. A missing, extra (under a mapped service), duplicate or different script fails the run; `report.sync` lists them. It also catches a stale Rojo session and another game's window.
- Seat: the run takes the machine-wide Studio seat for its process and frees it at the end (a dead run's seat is reclaimed). For a manual MCP session, hold it explicitly: `pnpm run studio:test seat acquire --owner <you>`, then `seat release --owner <you>`; `seat status` shows the holder. Inside a seat you hold, run with `STUDIO_SEAT_OWNER=<you> pnpm run studio:test ...`.
- Transport: step results come back in the `execute_luau` reply; the bulk sync manifest is printed in tagged chunks and reassembled from `~/Library/Logs/Roblox/*_last.log` (the reply is size-capped, localhost HTTP is refused).
- Report: `qa/runs/<run>/report.json` (gitignored) with the Studio name, sync result, tree hash and, per scenario, status, failure, duration, each step's value/error, console errors and capture paths. Exit code 0 only when every scenario passes. "User is not authorized to access Asset" alone is Studio infra: retried up to three times and marked `infra`.

## Limits

- Solo Play only: multi-client replication, saves/rejoin, real purchases and analytics need the test universe (docs/release.md).
- Studio MCP is a recent Studio feature; if it is missing or a tool changed, fall back to the manual smoke test in docs/testing.md and report the gap.
- Missing engine evidence is reported as "T2 pending: <ids>", never as passed.
