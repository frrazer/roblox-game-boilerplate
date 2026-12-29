---
name: roblox-qa
description: Use when proving engine behaviour for T2/T3 work (AGENTS.md tiers) - add or update a tests/e2e scenario, run the affected scenarios in the owner's open Studio, read the report, visual references, Locked screens and perf budget, and the integrator's full run and gate.
---

# roblox-qa

One agent drives Studio at a time, through the Studio seat; the others write scenarios and source only. Never start a Studio process, never run the Studio CLI or `RunScript`, never steal a seat, never kill a running `studio:test`.

Lune tests cannot see engine-only regressions (layout, replication, a stale Rojo session, duplicate scripts). Every new feature (T2+) has at least one end-to-end scenario; a pure-rule change needs a headless Lune test under `tests/` instead. Which proof a task needs: the tier table in [AGENTS.md](../../../AGENTS.md).

## Add a scenario

1. Create `tests/e2e/<Feature>/<id>.luau`, or `tests/e2e/<id>.luau` for the core (copy the nearest one). Directives:
   - `--@ scenario <id>` (first line, same id as the file name), `--@ fresh` (restart Play first), `--@ leaves` (a step disconnects the player, e.g. `player:Kick()` to reach `PlayerRemoving`: the runner stops Play after the scenario so the next one starts clean; put the leaving step last).
   - `--@ step <Edit|Server|Client> <label>`, followed by one `do ... end` block run in that datamodel. `error`/`H.check` fails the scenario; the returned value lands in the report. The block keeps the file valid Luau for StyLua.
   - `--@ capture <name>`: screenshot saved as `qa/runs/<run>/<id>-<name>.png` (`<id>-<device>-<name>.png` under a device) and listed in the report, then compared with its reference `qa/baselines/<name>-<device>.png` (`studio` without devices): the capture name is the screen. Look at every capture yourself.
   - `--@ devices all` or `--@ device phone,pc`: run the whole scenario once per named profile of `qa/devices.json` (phone, android, tablet, pc), always in that order whatever order you write. Add it when a screen must hold on every device.
   Any other directive fails the parse.
2. Devices (`qa/devices.json`, defined once; the integrator edits it): `phone` = newest iPhone preset (notch, touch controls), `android` = smallest Android preset (touch), `tablet` = newest iPad preset (touch), `pc` = Studio's own viewport without the simulator (mouse and keyboard). Presets are picked from Studio's Device Simulator list at run time; the report names the one used. In a device step, `H.device` is `{ profile, label, name, width, height, viewport, touch, notch }`; `H.touchJump()` returns the touch Jump button once shown, `H.safeInsets()` the notch/home-indicator insets in pixels. `boot-to-menu` asserts both per device: copy its `Client device` step.
3. Use the harness `H` (`tests/e2e/_harness.luau`): `H.waitFor`, `H.check`, `H.player`, `H.character`, `H.shown`, `H.log`, `H.holdCamera`, `H.feature(name, module)` (a feature's shared module). For menus: `H.ready`, `H.closeMenus`, `H.openMenu(name, tab?)`, `H.openTab`, `H.checkMenu(menu)` (panel and every key on this device), `H.tap`. Helpers one feature needs go in `tests/e2e/<Feature>/_harness.luau`. Step code runs in plugin context: required game modules are fresh copies, so require only pure config/rules. Set up test states with the Studio chat commands (`docs/features.md`), never by editing data or code.
4. Assert on real engine state: instances, `AbsolutePosition`, attributes, console. The runner fails a scenario on any server or client error/warning logged since it began that is not in `qa/console-allow.json`; add a pattern only for an unpublished-Studio limitation, with its reason in `why`.
5. A fast scenario that guards something every change can break may join `qa/core-scenarios.json` (integrator decision).
6. A feature's scenarios are selected from its folder name. Only a new core file needs a `qa/affected.json` entry: send it to the integrator in your report.
7. A step may return `{ metrics = { name = number } }`; metrics budgeted for the scenario in `qa/perf-budget.json` are checked after it (integrator sets budgets from measured runs).

## Run and read

- Preconditions (the owner's, not the agent's): Studio open and logged in on roblox-starter (`build/starter.rbxlx`), Rojo connected to this checkout, in Edit mode. Steps: [docs/testing.md](../../../docs/testing.md#automated-studio-scenarios).
- `pnpm run studio:test --affected` (core scenarios plus the ids your diff touches; `--affected --list` prints the selection without Studio) or `--only <id>,<id>` is a worker's T2 proof. A bare `pnpm run studio:test` (every scenario, writes `qa/last-run.json`) and `pnpm run gate` are the integrator's T3 steps; workers never run them, nor `--update-baselines` or `lock`. `--studio <name>` picks the window when several places are connected.
- Visual result per capture in `report.scenarios[].visual`: `pass`, `fail` (with `diff`, a `.diff.png` beside the capture), `no-baseline`, `updated`, `reopened`. A diff from an intended change: report "baseline pending owner review: <capture path>", do not iterate. A Locked screen diff fails the run; only an owner Ticket with `Reopens: <screen>` passed as `--ticket tickets/<...>.md` lets it change, and the owner still re-approves it through a validation round (docs/testing.md, Locked screens).
- The run refuses, without changing Studio, when: no `RobloxStudio` process runs, no or several places are connected, the place is an auto-recovery copy, the place is not in Edit (it never stops a Play it did not start), or the sync proof fails.
- Sync proof (`scripts/qa-sync.mjs`) before any Play: every Rojo-mapped script from `rojo sourcemap` is FNV-hashed on disk and read back from Studio's Edit datamodel. A missing, extra (under a mapped service), duplicate or different script fails the run; `report.sync` lists them. It also catches a stale Rojo session and another game's window.
- Seat: the run takes the machine-wide Studio seat for its process and frees it at the end (a dead run's seat is reclaimed). For a manual MCP session, hold it explicitly: `pnpm run studio:test seat acquire --owner <you>`, then `seat release --owner <you>`; `seat status` shows the holder. Inside a seat you hold, run with `STUDIO_SEAT_OWNER=<you> pnpm run studio:test ...`.
- Transport: step results come back in the `execute_luau` reply; the bulk sync manifest is printed in tagged chunks and reassembled from `~/Library/Logs/Roblox/*_last.log` (the reply is size-capped, localhost HTTP is refused).
- Report: `qa/runs/<run>/report.json` (gitignored) with the Studio name, sync result, tree hash, `full`, the Locked screen state (`locks`: reopened screens, Theme re-approval) and, per scenario run, status, failure, duration, each step's value/error, console errors, capture paths, `visual`, `metrics` and, under a device, `device` (profile, preset name, size, viewport, each shot's pixel size). `report.devices` lists every profile that ran, phone first, with its preset and its captures: one menu capture per device for `boot-to-menu`. Exit code 0 only when every scenario run passes.
- Device runs: the simulator is set in Edit with Play stopped (its setters refuse Play), at landscape and actual resolution, so each device restarts Play. A simulated capture narrower than half the device width fails (a thumbnail, not the device). After the scenario the runner restores the owner's simulator device, orientation and scaling mode. "User is not authorized to access Asset" alone is Studio infra: retried up to three times and marked `infra`.

## Limits

- Solo Play only: multi-client replication, saves/rejoin, real purchases and analytics need the test universe (docs/release.md).
- Studio MCP and `StudioDeviceSimulatorService` are recent Studio features; if either is missing or a tool changed, fall back to the manual smoke test in docs/testing.md and report the gap. The simulator emulates screen size, safe area and touch UI, not a real device's performance, GPU or OS keyboard: real-device checks stay live-only.
- Missing engine evidence is reported as "T2 pending: <ids>", never as passed.
