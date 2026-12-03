# Verification

`pnpm run check` checks formatting without modifying files, analyzes house Luau against pinned Roblox definitions, runs local assertions, validates skill discovery/source paths, then builds a place. Use `pnpm run format` to apply formatting intentionally.

Local tests cover pure modules, plus real server services loaded through `tests/lib/harness.luau` with stubbed engine, data and dependency services. Engine-dependent behavior (physics, replication, UI) requires Studio; Lune is not a Roblox server emulator.

## Automated Studio scenarios

`pnpm run studio:test` runs the `tests/e2e` scenarios in the owner's already open, logged-in Studio through Studio's MCP server. It never launches Studio or runs the Studio CLI: that logged the owner out before. Before any Play it proves Studio runs the files on disk (sync proof) and refuses otherwise; it takes the machine-wide Studio seat so two agents never drive Studio at once. Workers run `--only <id>,<id>` (T2); the full run is the integrator's (T3). How to write and read scenarios: [roblox-qa](../.agents/skills/roblox-qa/SKILL.md).

Live run (owner or integrator; macOS):

1. `pnpm run build`, then open `build/starter.rbxlx` in Studio yourself (logged in) and confirm the window holds this starter (step 1 below). No other place may be connected, or pass `--studio <part of its name>`. Leave it in Edit mode.
2. `pnpm run dev` in this checkout and connect the Studio Rojo plugin to localhost:34873. Do not edit mapped scripts in Studio afterwards.
3. Check nobody holds the seat: `pnpm run studio:test seat status` prints `null`, or the holder to wait for.
4. `pnpm run studio:test --only boot-to-menu`. Expect `sync OK: ...`, then one `PASS boot-to-menu@<device> [<preset>] ... captures: qa/runs/<run>/boot-to-menu-<device>-menu.png` per device (phone, android, tablet, pc, in that order), the `device <profile> [<preset>]: <capture>` summary and `PASS run <run>`; the runner stops the Play it started and puts the Device Simulator back as it found it.
5. Open the four captures: the loading screen is gone and the Hud (coin counter, buttons) is on screen; the daily reward window may be open on top. On phone the notch side is inset and the touch thumbstick and Jump button show; android and tablet show the touch controls; pc shows none. Report the run id and the capture paths from `report.devices`.

Devices are defined once in `qa/devices.json`; a scenario opts in with `--@ devices all` or `--@ device phone,pc` ([roblox-qa](../.agents/skills/roblox-qa/SKILL.md)). Studio's Device Simulator emulates screen size, safe area and touch UI only: performance, real GPUs and the OS keyboard need a real phone (docs/release.md).

A refusal names its cause: `No Roblox Studio is running`, `in Play mode` (stop Play yourself; the runner never stops a Play it did not start), `connected Studio places` (pick one with `--studio`), `auto-recovery copy`, `not running the files on disk` (reconnect Rojo to this checkout), `Studio seat held by` (wait; never steal or delete the lease). Never kill a running `studio:test`: let it finish, its seat frees itself when the process ends. Without a seat or a synced Studio, stop at T1 and report "T2 pending: <ids>".

## First Studio smoke test

1. Build, open build/starter.rbxlx in a separate Studio window, and connect Rojo on localhost:34873. The file name is distinct on purpose: other projects also build a `game.rbxlx`, and opening the wrong one lets Rojo inject this starter into another game.
   Before anything else, confirm the window holds this starter: in Edit, `workspace.StarterMap` and `ServerScriptService.Services.TelemetryService` exist and `workspace` has no unrelated top-level content. Stop if it does not.
2. Identify that window with `list_roblox_studios` and `set_active_studio`. Start Play with `start_stop_play`, wait a few seconds, then read `get_console_output`. A healthy start prints, in any order:

   ```text
   [Roblox House Starter] Server services ready
   [Roblox House Starter] Client controllers ready
   [Roblox House Starter] Player data loaded
   [Roblox House Starter] Packet round trip <n> ms
   [DebugService] Studio commands ready: ...
   ```

   Any `[System.Init]`/`[System.Start]` error, `[UIController] ... screen disabled` or missing line is a failure. `DataStores unavailable ... using mock data` is expected in an unpublished place.
3. Feature pass, using the Studio test commands (docs/architecture.md):
   - The loading screen fades out, then the daily reward window opens by itself. Claim it: a notification shows the coins and the counter rises.
   - Walk into a gold coin with `character_navigation`: the counter rises by one and the coin reappears after ten seconds.
   - Open the player list: `Coins` matches the counter.
   - The Hud Shop button shows a SALE badge until the shop is opened once. Deals shows today's discounted item with a live countdown, the two biggest coin packs and the pass.
   - Items: an item you cannot afford shows `Need 💰 N` in red; clicking it notifies and switches to the Coins tab. Type `/cash 20`, buy the Red Hat: `Owned ✓`, counter minus three, a notification. Buying again says `You already own this.` The deal item is charged at the discounted price.
   - Robux buttons show `Soon` while ids are 0 and clicking them notifies; with real ids they show the Roblox price.
   - `/pass DoubleCoins`, then pick up a coin: plus two.
   - Settings: press minus on Music; the value drops by 10%. Stop and replay: with mock data it resets, which is expected.
   - Starter quests (top-left): claiming the daily reward and opening the shop tick their rows, notify `Quest complete` and pay; the counter reads 2/5.
   - `/unlock`, Inventory: equip Speed Boots; the button reads Equipped and `Humanoid.WalkSpeed` is 24.
   - Rewards: redeem `welcome` (+50), then again (`You already used that code.`).
   - The board beside the spawn lists you with a gold medal (refreshes every minute).
   - `/daily`, reopen Daily: day 2 is claimable.
   - The console shows `[Analytics]` lines in this order over the pass: `onboarding 1 Joined`, the daily `economy Source ... TimedReward`, `economy Source 1 Gameplay Coin`, `onboarding 2 FirstCoin`, `shop 1 Opened`, `onboarding 3 OpenedShop`, `economy Sink 3 Shop RedHat`, `shop 2 Purchased RedHat`, `onboarding 4 FirstPurchase`.
   Take a `screen_capture` of the Hud, Shop and Settings, including a narrow (mobile) viewport.
4. Verify spawn, camera, reset and server/client startup. Stop Play afterwards.
5. Use Studio's multi-client server test for replication, independent player data and disconnect cleanup. A solo test cannot certify multiplayer behavior.
6. Test reconnect/persistence in a separate test universe with the intended DataStore permissions. Studio mock fallback is not persistence verification.
7. Before monetization, test duplicate receipts, unknown products, save failure, reconnect and concurrent callbacks. Local mocked tests are only a regression guard.

Record which checks were actually run. Never call a prototype production-safe based solely on a successful build.
