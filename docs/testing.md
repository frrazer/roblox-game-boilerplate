# Verification

`pnpm run check` checks formatting without modifying files, analyzes house Luau against pinned Roblox definitions, runs local assertions, validates skill discovery/source paths, then builds a place. Use `pnpm run format` to apply formatting intentionally.

Local tests cover pure modules, plus real server services loaded through `tests/lib/harness.luau` with stubbed engine, data and dependency services. Engine-dependent behavior (physics, replication, UI) requires Studio; Lune is not a Roblox server emulator.

## Automated Studio scenarios

`pnpm run studio:test` runs the `tests/e2e` scenarios in the owner's already open, logged-in Studio through Studio's MCP server. It never launches Studio or runs the Studio CLI: that logged the owner out before. Before any Play it proves Studio runs the files on disk (sync proof) and refuses otherwise; it takes the machine-wide Studio seat so two agents never drive Studio at once. Workers run `--affected` (or `--only <id>,<id>`) for T2; the full run and the gate are the integrator's (T3). How to write and read scenarios: [roblox-qa](../.agents/skills/roblox-qa/SKILL.md).

Live run (owner or integrator; macOS):

1. `pnpm run build`, then open `build/starter.rbxlx` in Studio yourself (logged in) and confirm the window holds this starter (step 1 below). No other place may be connected, or pass `--studio <part of its name>`. Leave it in Edit mode.
2. `pnpm run dev` in this checkout and connect the Studio Rojo plugin to localhost:34873. Do not edit mapped scripts in Studio afterwards.
3. Check nobody holds the seat: `pnpm run studio:test seat status` prints `null`, or the holder to wait for.
4. `pnpm run studio:test --only boot-to-menu`. Expect `sync OK: ...`, then one `PASS boot-to-menu@<device> [<preset>] ... captures: qa/runs/<run>/boot-to-menu-<device>-menu.png` per device (phone, android, tablet, pc, in that order), the `device <profile> [<preset>]: <capture>` summary and `PASS run <run>`; the runner stops the Play it started and puts the Device Simulator back as it found it.
5. Open the four captures: the loading screen is gone and the Hud (coin counter, buttons) is on screen; the Rewards menu may be open on top. On phone the notch side is inset and the touch thumbstick and Jump button show; android and tablet show the touch controls; pc shows none. Report the run id and the capture paths from `report.devices`.

Every Studio Play is silent by default, including manual and automated sessions. To audition sound, set the boolean attribute `Workspace.StudioSound` to `true` in the starter. Clear it or set it to `false` to mute again. A scenario can opt in for its Play clone by setting the attribute in a client step. Saved Music and Effects values remain available to assertions. Published clients use the normal audio path.

Devices are defined once in `qa/devices.json`; a scenario opts in with `--@ devices all` or `--@ device phone,pc` ([roblox-qa](../.agents/skills/roblox-qa/SKILL.md)). Studio's Device Simulator emulates screen size, safe area and touch UI only: performance, real GPUs and the OS keyboard need a real phone (docs/release.md).

A refusal names its cause: `No Roblox Studio is running`, `in Play mode` (stop Play yourself; the runner never stops a Play it did not start), `connected Studio places` (pick one with `--studio`), `auto-recovery copy`, `not running the files on disk` (reconnect Rojo to this checkout), `Studio seat held by` (wait; never steal or delete the lease). Never kill a running `studio:test`: let it finish, its seat frees itself when the process ends. Without a seat or a synced Studio, stop at T1 and report "T2 pending: <ids>".

## Affected scenarios

`pnpm run studio:test --affected [ref]` runs the core scenarios (`qa/core-scenarios.json`) plus those the diff since the merge-base with `ref` touches (default: `base` in `qa/affected.json`, the integration branch); committed, staged, unstaged and untracked files all count. `--affected --list` prints the selection with a reason per id and never touches Studio. Mapping (`scripts/affected.mjs`, `qa/affected.json`):

- A changed `tests/e2e/<id>.luau` selects that id; a reference `qa/baselines/<screen>-<device>.png` selects the scenarios that capture `<screen>`.
- A file matched by a `qa/affected.json` entry (`paths` globs, `**` any depth) selects that entry's `scenarios`.
- The kit and Theme (`src/client/UI/**`), the harness (`tests/e2e/_*`), the runner (`scripts/studio-test.mjs`, `studio-seat`, `qa-*`), the QA policy (`qa/console-allow`, `devices`, `locks`, `perf-budget`), the build mapping and vendored packages select every scenario.
- Docs, tickets, tools, Lune tests, `assets/source/**`, other scripts and `qa/rounds` select nothing beyond the core.
- A file of a feature (`src/*/Features/<Name>/**`) selects that feature's scenarios (`tests/e2e/<Name>/*`), with no entry to write; its `_harness.luau` selects them too.
- Anything else no entry maps (a new core service or screen), or whose entry names only scenarios that do not exist yet, selects every scenario: fail safe, more never less. A new core file adds its entry (integrator, from the worker's report).

## Visual references and Locked screens

Every capture is compared with its reference `qa/baselines/<screen>-<device>.png`, where `<screen>` is the `--@ capture` name and `<device>` the profile key (`studio` without devices). `scripts/qa-visual.mjs` (plain Node, no dependency) reduces both to 480 px wide; a pixel changed when a channel moves by more than 24; more than 3% changed pixels is a diff, written next to the capture as `<capture>.diff.png` (changed pixels in magenta). A capture with no reference is reported `no-baseline` and passes; a reference that differs fails the run ("baseline pending owner review"). `--update-baselines` (integrator, after inspected diffs and an owner yes) records the run's captures as references; such a run is partial.

A **Locked screen** (`GLOSSARY.md`) is an owner-approved screen whose references are frozen. `qa/locks.json` records each one with its approval round, the sha256 of every approved capture and the Theme hash it was approved under; `scripts/qa-locks.mjs` holds the rule.

- **Locking.** Only `pnpm run studio:test lock --round <id> [--screen a,b]` writes a locked reference. It recomputes the round's decision from `qa/rounds/<id>/answers.json` ([validation.md](validation.md)) and refuses an `answers.json` without the read command's stamp (`readBy`, the page's `artifactUrl`, `readAt`),  a screen not approved on every device, a round captured under another Theme (`themeHash` in `round.json`), and a capture whose bytes are not the file the owner judged (sha256). Commit `qa/locks.json`, `qa/baselines/` and the round together.
- **Re-recording.** `--update-baselines` on scenarios that capture a locked screen is refused before Studio is touched, naming what is needed: an owner Ticket that reopens the screen, a validation round with an owner yes, then `lock --round`.
- **Reopening.** A locked screen's diff fails the run unless the run's Ticket reopens it: `pnpm run studio:test --affected --ticket tickets/<...>.md`, where the Ticket (a file under `tickets/`, owner-written) has a line `Reopens: <screen>[, <screen>]`. A reopened screen that changed is reported `reopened`, the run passes for it, and the gate still asks for owner re-approval. A device the screen was not approved on fails the same way.
- **Theme.** A Theme (`src/client/UI/Theme.luau`) whose hash differs from a locked screen's reopens it: the run reports "owner re-approval needed" and does not fail on it; the gate refuses until a new round under the new Theme is approved and locked.
- **Frozen Theme.** The Theme is frozen even with no Locked screen: `qa/locks.json` `themeHash` is the owner-approved Theme, and the gate fails on any other hash with "Theme changed: owner re-approval needed (Ticket with Reopens: Theme)". Only `pnpm run studio:test lock --theme --ticket tickets/<...>.md --round <id>` re-baselines it: the Ticket needs a line `Reopens: Theme`, and the round must be read back, captured under the current Theme and approve at least one screen. It records the new hash and `themeApproval` (round, Ticket, approved screens). Never edit the hash by hand.
- **The main menu** (`boot-to-menu`, capture `menu`, four devices) is not locked yet: no owner approval round exists. `qa/locks.json` lists it under `pending`; lock it with `lock --round <id>` once a round approves it.

## Perf budget

`qa/perf-budget.json` budgets metrics per scenario: `scenarios.<id>.<metric>` with `max` and/or `min`, `optional: true` for a metric that may be unavailable (reported under `unmeasured`). A scenario step returns `{ metrics = { name = number } }`; the steps' metrics are merged and checked after the scenario, and a busted or missing budgeted metric fails that scenario run (`perf ...` in `failures`). Budgets come from measured runs only (highest of several runs plus about 15%, run ids in `measuredRuns`). Empty in the starter: no perf scenario has been measured on a live Studio yet.

## Gate

`pnpm run gate` is the integrator's T3 check, once per batch; workers run `pnpm run check` and `pnpm run studio:test --affected` only. It runs `check`, then reads `qa/last-run.json`, which only a full `pnpm run studio:test` (no `--only`, `--affected` or `--update-baselines`) writes (local evidence, gitignored: the integrator's full run regenerates it for each batch), and fails on any of:

- the last full run failed, was partial, has no sync proof, or tested another tree (the tree hash covers every Rojo-mapped path, the runner, scenarios, references, `qa/locks.json` and the perf budget);
- a scenario not green on every device it ran on;
- a Locked screen diff, or a Locked screen no scenario captured;
- a busted perf budget;
- a Locked screen waiting for owner re-approval (reopened and changed, or approved under another Theme);
- a Theme whose hash is not `qa/locks.json` `themeHash` (or no recorded hash).

## First Studio smoke test

1. Build, open build/starter.rbxlx in a separate Studio window, and connect Rojo on localhost:34873. The file name is distinct on purpose: other projects also build a `game.rbxlx`, and opening the wrong one lets Rojo inject this starter into another game.
   Before anything else, confirm the window holds this starter: in Edit, `workspace.StarterMap` and `ServerScriptService.Services.TelemetryService` exist and `workspace` has no unrelated top-level content. Stop if it does not.
2. Identify that window with `list_roblox_studios` and pass its `studio_id` to every tool. Start Play with `start_stop_play`, wait a few seconds, then read `get_console_output`. A healthy start prints, in any order:

   ```text
   [Roblox House Starter] Server services ready
   [Roblox House Starter] Client controllers ready
   [Roblox House Starter] Player data loaded
   [Roblox House Starter] Packet round trip <n> ms
   [DebugService] Studio commands ready: cash, daily, notify, pass, pet, reset, unlock
   ```

   With features removed, the commands line lists only the kept ones (`/cash`, `/notify`, `/reset` always). Any `[System.Init]`/`[System.Start]` error, `[UIController]` warning or missing line is a failure. `DataStores unavailable ... using mock data` is expected in an unpublished place.
3. Feature pass, using the Studio test commands (docs/architecture.md):
   - The loading screen fades out, then the Rewards menu opens by itself on its Daily tab. Claim it: a notification shows the coins and the counter rises.
   - Walk into a gold coin with `character_navigation`: the counter rises by one and the coin reappears after ten seconds.
   - Open the player list: `Coins` matches the counter.
   - The Hud Shop key shows a red dot until the shop is opened once. The Shop menu shows today's deal with the real time left in the UTC day, then the coin items, the Robux coin packs and the passes (docs/features/shop.md).
   - Items: an item you cannot afford shows `Need N` (red key); tapping it notifies. Type `/cash 20`, buy the Red Hat: its key reads `Owned`, the counter drops by its price, a notification. The deal item is charged at the discounted price.
   - Robux keys show `Soon` while ids are 0 and tapping them notifies; with real ids they show the Roblox price and open the Roblox prompt.
   - `/pass DoubleCoins`, then pick up a coin: plus two.
   - Settings: tap Music's key; it steps to the next level (50% to 75%, 100% wraps to Off) and the music volume follows. Stop and replay: with mock data it resets, which is expected.
   - Tutorial (a fresh profile, or `/reset` and rejoin): the card at the top walks move, grab a coin (gold beam), equip a pet in Items (arrow on the Hud key, then its Equip key) and open the shop, then notifies `Tutorial complete` and pays 25 once (docs/features/tutorial.md).
   - Inventory: the starter Pup is listed and equipped and follows you. `/pet <id>` adds another; equip it and it follows too. `/unlock`, equip Speed Boots; its key reads Equipped and `Humanoid.WalkSpeed` is 24.
   - Rewards, Codes tab: redeem `welcome` (+50), then again (`You already used that code.`).
   - The board beside the spawn lists you with a gold medal (refreshes every minute); its `View all` prompt opens the Leaderboard menu with your rank first.
   - `/daily`, reopen Rewards: day 2 is claimable. On its Quests tab the `Daily` quest is done after the claim; claim it and the counter rises.
   - The console shows `[Analytics]` lines in this order over the pass: `onboarding 1 Joined`, the daily `economy Source ... TimedReward`, `DailyClaimed 1`, `economy Source 1 Gameplay Coin`, `onboarding 2 FirstCoin`, `onboarding 3 OpenedShop`, `funnel Shop 1 Opened`, `economy Sink <price> Shop RedHat`, `Purchase <price> Item RedHat Coins`, `funnel Shop 2 Purchased RedHat`, `onboarding 4 FirstPurchase`.
   Take a `screen_capture` of the Hud, Shop and Settings, including a narrow (mobile) viewport.
4. Verify spawn, camera, reset and server/client startup. Stop Play afterwards.
5. Use Studio's multi-client server test for replication, independent player data and disconnect cleanup. A solo test cannot certify multiplayer behavior.
6. Test reconnect/persistence in a separate test universe with the intended DataStore permissions. Studio mock fallback is not persistence verification.
7. Before monetization, test duplicate receipts, unknown products, save failure, reconnect and concurrent callbacks. Local mocked tests are only a regression guard.

Record which checks were actually run. Never call a prototype production-safe based solely on a successful build.
