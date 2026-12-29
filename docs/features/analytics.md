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
| `:Funnel(player, funnel, step, stepName, item?)` (ShopService: `Shop`, 1 `Opened`, 2 `Purchased`) | funnel `<funnel>` | Funnels | `funnel Shop <n> <step> <item>` |
| `:Economy(player, flow, amount, type, sku)` | economy, currency `Coins` | Economy | `economy ...` |
| `:Purchase(player, kind, sku, price)` (ShopService for coin items, PurchaseService per granted receipt, GamePassService per pass bought) | custom `Purchase`, value = price paid, fields 01 kind (`Item`, `Product`, `GamePass`), 02 sku, 03 currency (`Coins` or `Robux`) | Custom events | `Purchase <price> <kind> <sku> <currency>` |
| `:Custom(player, name, value?, ...fields)`: a feature's own event | custom `<name>`, up to three fields | Custom events | `<name> <value> <fields>` |
| `:Custom(player, "DailyClaimed", streak)` (DailyRewardService) | value = streak day | Custom events | `DailyClaimed <streak>` |
| `:Custom(player, "QuestCompleted", 1, id)` / `"QuestClaimed"` (QuestService) | field 01 = quest id | Custom events | `QuestCompleted 1 <id>` / `QuestClaimed 1 <id>` |
| `:Custom(player, "ScriptError", 1, side, key)` (ErrorReportService) | fields 01 side, 02 key | Custom events | `ScriptError 1 <side> <key>` |

Departure point: the session keeps the last screen (`Loading` until one opens), the last stage and the last onboarding step reached (`None` until then); `SessionEnd` sends them. Retention (day 1, day 7) is computed by Roblox from joins and needs no event.

## Rules

- Screen names come from clients, so `ScreenOpened` drops any name that is not `Hud` or a `Config/Menus` entry: a new menu needs no edit here.
- Stage names are game data, not client input: call `:StageReached` from the server system that decides the stage.
- The onboarding steps are a fixed list at the top of the module; append, never renumber. A funnel's steps belong to the feature that reports them. No personal data in fields.
- `UIController:Open` sends every screen it opens through the `ScreenOpened` packet (`Packet.String`, rate-limited); the server forwards it to `:ScreenOpened`.
- Features call `TelemetryService`; it never names them, so they stay removable.

## Tests

- Headless: `tests/telemetry.luau` (event shaping, purchases, session duration and departure point, unknown screens dropped, Studio printing, failures contained, single-module scan).
- Headless, per feature: `tests/Features/Robux/purchases.luau` and `tests/Features/Robux/offers.luau` (`Purchase` once per grant), `tests/Features/Daily/daily-reward-service.luau` and `tests/Features/Quests/quests-service.luau` (daily and quest events).
- Studio: `tests/e2e/analytics-session.luau` observes session start, `screen Hud` (the Hud opens on every boot) and session end, by kicking the player last; its `--@ leaves` directive makes the runner stop Play afterwards. Not yet run live.
