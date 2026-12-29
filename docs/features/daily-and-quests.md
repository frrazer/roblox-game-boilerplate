# Daily reward and daily quests

Goal: give players a reason to come back every day. Both run on the server clock (UTC days); screens only show
state and ask to claim.

## What the player sees

Both are tabs of the Rewards menu (`Config/Menus`).

- **Daily** (`src/client/Features/Daily/Page.luau`): the menu opens by itself on this tab once per session when a
  reward is waiting, and puts a red dot on the HUD key and the tab. One card per day of the config (`Day1`..`Day7`),
  the last the big prize: claimed days have a check, today is put forward, later days have a lock. Today's `Claim` key
  is in the footer.
- **Quests** (`src/client/Features/Quests/Page.luau`): one row per quest (`Quest<Id>`): its title, progress and reward,
  and a `Claim` key once it is done; a claimed quest reads `Done`. The footer counts down to the next midnight UTC. A
  red dot says a reward waits. The `Daily` quest exists only in a game that keeps the Daily feature.

## Files

| Part | File |
| --- | --- |
| Daily streak rules (pure, shared) | `src/shared/Features/Daily/Rules.luau` |
| Daily reward amounts | `src/shared/Features/Daily/Config.luau` (`Rewards`) |
| Daily reward authority | `src/server/Features/Daily/DailyRewardService.luau` (`ClaimDaily`) |
| The UTC day both change on, and its countdown (core) | `src/shared/Utils/Day.luau` |
| Quest rules (pure, shared): progress, completion, claim, view | `src/shared/Features/Quests/Rules.luau` |
| Quest list | `src/shared/Features/Quests/Config.luau` |
| Quest authority | `src/server/Features/Quests/QuestService.luau` (`ClaimQuest`) |
| Saved state | each feature's server `Data.luau`: `PlayerData.Daily` (`LastClaimDay`, `Streak`), `PlayerData.Quests` (`Day`, `Progress`, `Claimed`) |
| Pages | `src/client/Features/Daily/Page.luau`, `src/client/Features/Quests/Page.luau` |
| Tests | `tests/Features/Daily/*`, `tests/Features/Quests/*`; Studio `tests/e2e/Daily/daily.luau`, `tests/e2e/Quests/quests.luau` |

## Rules

- A quest state belongs to one UTC day (`Quests.Day`). Read on a later day it is fresh: progress and claims reset
  without a timer or a save at midnight.
- Progress only grows, clamps at the goal, and a quest is reported complete once. A claim pays only a completed,
  unclaimed quest of today, once; the coins and the claim are written in the same frame, with no yield.
- Quest kinds: `Coins` (any rise of `Cash`, except quest payouts), `Minutes` (QuestService's minute tick for every
  loaded player), `Daily` (`PlayerData.Daily` written with today's `LastClaimDay`, which only DailyRewardService
  does; `/reset` writes day 0 and does not count). A game adds a kind with an entry of that `Kind` in `Features/Quests/Config.luau`
  and a `services.QuestService:Progress(player, "<Kind>", amount)` call in the server system that decides it.
- Clients send only `ClaimDaily` (no argument, 2/s) and `ClaimQuest(id)` (3/s). The server checks the id is a
  string naming a quest of the config and recomputes everything from saved data and its own clock.
- Ids are saved: append quests, never rename an `Id`.

## Analytics

All through `TelemetryService` (docs/features/analytics.md); Studio prints `[Analytics] ...`.

| Call | Roblox event | Studio print |
| --- | --- | --- |
| `:Custom(player, "DailyClaimed", streak)` | custom `DailyClaimed`, value = streak day | `DailyClaimed <streak>` |
| `:Custom(player, "QuestCompleted", 1, id)` | custom `QuestCompleted`, field 01 = quest id | `QuestCompleted 1 <id>` |
| `:Custom(player, "QuestClaimed", 1, id)` | custom `QuestClaimed`, field 01 = quest id | `QuestClaimed 1 <id>` |
| `:Economy(... "Source", coins, TimedReward, sku)` | economy `Coins` | `economy Source <n> TimedReward DailyDay<n>` / `DailyQuest_<id>` |

Opening the menu is reported as `screen Rewards`.

## Tests

- Headless: `tests/Features/Daily/daily-reward-service.luau` (claim through the packet, same-day refusal, streak extend and
  reset, telemetry), `tests/Features/Quests/quests.luau` (rules, config, saved field), `tests/Features/Quests/quests-service.luau` (QuestService
  through the harness: coins and daily progress, completion once, claim validated and paid once, next-day reset).
- Studio (`--@ devices all`): `daily` (the menu opens by itself, rows and keys hold on the device, tap Claim, coins
  rise, day 1 shows claimed; captures `open`, `claimed`), `quests` (rows and keys hold, the Daily quest is completed
  and claimed with taps; captures `open`, `claimed`). Not yet run live.
- Test states: `/daily` (reward claimable again), `/reset` (streak back to zero; quests keep today's state).

## Live only

Retention effects, the dashboard events and multi-day streaks across real days need a published test universe;
Studio mock data resets every Play.
