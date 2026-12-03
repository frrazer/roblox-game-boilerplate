# Analytics

Goal: know retention, fun and session length, and where and when players quit. Roblox's built-in `AnalyticsService` only: no third-party provider, no `HttpService` call.

## One reporting module

`src/server/Services/TelemetryService.luau` is the only file that touches `AnalyticsService`. Game code calls `services.TelemetryService:<Call>(...)` from the server. `tests/telemetry.luau` fails if `AnalyticsService` appears anywhere else under `src/`, so a second provider can later be added inside this one module without touching callers.

Calls are server-only, never yield and never throw (failures are warned). In Studio nothing is sent: each event prints `[Analytics] ...`, which is what playtests and the `analytics-session` scenario read. Roblox records events from published servers only; results appear in the Creator Hub (Analytics).

## Events

| Call or trigger | Roblox event | Dashboard | Studio print |
| --- | --- | --- | --- |
| player joins (`Players.PlayerAdded`, automatic) | custom `SessionStart`, value 1 | Custom events | `session start` |
| player leaves (`Players.PlayerRemoving`, automatic; also every open session on shutdown) | custom `SessionEnd`, value = seconds played, fields 01 last screen, 02 last stage, 03 last onboarding step | Custom events (break down by field for departure points) | `session end <s> <screen> <stage> <step>` |
| `:ScreenOpened(player, screen)` | custom `ScreenOpened`, field 01 screen | Custom events | `screen <name>` |
| `:StageReached(player, level, name?)` | progression `Stage`, status Start, level | Progression | `stage <level> <name>` |
| `:Onboarding(player, step)` | onboarding funnel | Funnels | `onboarding <n> <step>` |
| `:ShopStep(player, step, itemId?)` | funnel `Shop` | Funnels | `shop <n> <step>` |
| `:Economy(player, flow, amount, type, sku)` | economy, currency `Coins` | Economy | `economy ...` |
| `:Purchase(player, kind, sku, price)` (ShopService for coin items, PurchaseService per granted receipt, GamePassService per pass bought) | custom `Purchase`, value = price paid, fields 01 kind (`Item`, `Product`, `GamePass`), 02 sku, 03 currency (`Coins` or `Robux`) | Custom events | `purchase <kind> <sku> <price> <currency>` |
| `:DailyClaimed(player, streak)` (DailyRewardService) | custom `DailyClaimed`, value = streak day | Custom events | `daily claimed <streak>` |
| `:QuestCompleted(player, id)` / `:QuestClaimed(player, id)` (QuestService) | custom `QuestCompleted` / `QuestClaimed`, field 01 = `Config/Quests` id | Custom events | `quest completed <id>` / `quest claimed <id>` |
| `:Custom(player, name, value?)` / `:Error(...)` | custom event | Custom events | `custom ...` / `error ...` |

Departure point: the session keeps the last screen (`Loading` until one opens), the last stage and the last onboarding step reached (`None` until then); `SessionEnd` sends them. Retention (day 1, day 7) is computed by Roblox from joins and needs no event.

## Rules

- Screen names come from clients, so `ScreenOpened` drops any name not in `SCREENS` at the top of the module. Add a screen there when the game adds one; keep values few and fixed (dashboard cardinality).
- Stage names are game data, not client input: call `:StageReached` from the server system that decides the stage.
- Step lists are fixed at the top of the module; append, never renumber. No personal data in fields.
- `UIController:Open` sends every screen it opens through the `ScreenOpened` packet (`Packet.String`, rate-limited); the server forwards it to `:ScreenOpened`. `tests/telemetry.luau` fails if a `UIController` screen is missing from `SCREENS`.
- Optional modules (the platformer) call `TelemetryService`; it never names them, so they stay removable.

## Tests

- Headless: `tests/telemetry.luau` (event shaping, session duration and departure point, unknown screens dropped, Studio printing, failures contained, single-module scan).
- Headless, per feature: `tests/purchases.luau` and `tests/shop.luau` (`Purchase` once per grant), `tests/daily-reward-service.luau` and `tests/quests-telemetry.luau` (daily and quest events).
- Studio: `tests/e2e/analytics-session.luau` observes session start, `screen Hud` (the Hud opens on every boot) and session end, by kicking the player last; its `--@ leaves` directive makes the runner stop Play afterwards. Not yet run live.
