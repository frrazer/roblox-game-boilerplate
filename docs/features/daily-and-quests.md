# Daily reward and daily quests

Goal: give players a reason to come back every day. Both run on the server clock (UTC days); screens only show
state and ask to claim.

## What the player sees

- **Daily reward** (`Screens/DailyReward.luau`, kit Shell, pink band): opens by itself once per session when a
  reward is waiting, or from the Hud `DailyButton`. A streak row, then the streak calendar: one row per day of
  `GameConfig.DailyRewards` (`Day1`..`Day7`): claimed days have a check, today has a gift icon and the streak summary holds the `Claim` key, later days a
  lock. A last row shows today's quest count and the `QuestsButton` key.
- **Daily quests** (`Screens/Quests.luau`, kit Shell, blue band): the `Reset` row counts down to the next midnight
  UTC, then one row per quest (`Quest<Id>`): its title, `progress/goal` and reward, and a `Claim` key lit only when
  the quest is done; a claimed quest's key reads `Done`.

## Files

| Part | File |
| --- | --- |
| Daily streak rules (pure, shared) | `src/shared/Utils/DailyReward.luau` |
| Daily reward amounts | `GameConfig.DailyRewards` |
| Daily reward authority | `src/server/Services/DailyRewardService.luau` (`ClaimDaily`) |
| Quest rules (pure, shared): day, progress, completion, claim, view | `src/shared/Utils/DailyQuests.luau` |
| Quest list | `src/shared/Config/Quests.luau` |
| Quest authority | `src/server/Services/QuestService.luau` (`ClaimQuest`) |
| Saved state | `PlayerData.Daily` (`LastClaimDay`, `Streak`), `PlayerData.Quests` (`Day`, `Progress`, `Claimed`) |
| Screens | `Screens/DailyReward.luau`, `Screens/Quests.luau` (ScreenGuis `DailyReward`, `Quests`) |
| Tests | `tests/daily-reward-service.luau`, `tests/quests.luau`, `tests/quests-service.luau`, `tests/quests-telemetry.luau`; Studio `tests/e2e/daily.luau`, `tests/e2e/quests.luau` |

## Rules

- A quest state belongs to one UTC day (`Quests.Day`). Read on a later day it is fresh: progress and claims reset
  without a timer or a save at midnight.
- Progress only grows, clamps at the goal, and a quest is reported complete once. A claim pays only a completed,
  unclaimed quest of today, once; the coins and the claim are written in the same frame, with no yield.
- Quest kinds: `Coins` (any rise of `Cash`, except quest payouts), `Minutes` (QuestService's minute tick for every
  loaded player), `Daily` (`PlayerData.Daily` written with today's `LastClaimDay`, which only DailyRewardService
  does; `/reset` writes day 0 and does not count). A game adds a kind with a `Config/Quests` entry of that `Kind`
  and a `services.QuestService:Progress(player, "<Kind>", amount)` call in the server system that decides it.
- Clients send only `ClaimDaily` (no argument, 2/s) and `ClaimQuest(id)` (3/s). The server checks the id is a
  string naming a quest of the config and recomputes everything from saved data and its own clock.
- Ids are saved: append quests, never rename an `Id`.

## Analytics

All through `TelemetryService` (docs/features/analytics.md); Studio prints `[Analytics] ...`.

| Call | Roblox event | Studio print |
| --- | --- | --- |
| `:DailyClaimed(player, streak)` | custom `DailyClaimed`, value = streak day | `daily claimed <streak>` |
| `:QuestCompleted(player, id)` | custom `QuestCompleted`, field 01 = quest id | `quest completed <id>` |
| `:QuestClaimed(player, id)` | custom `QuestClaimed`, field 01 = quest id | `quest claimed <id>` |
| `:Economy(... "Source", coins, TimedReward, sku)` | economy `Coins` | `economy Source <n> TimedReward DailyDay<n>` / `DailyQuest_<id>` |

`DailyReward` and `Quests` are on the `SCREENS` allowlist, so each opening is reported as `screen <name>`.

## Tests

- Headless: `tests/daily-reward-service.luau` (claim through the packet, same-day refusal, streak extend and
  reset, telemetry), `tests/quests.luau` (rules, config, saved field), `tests/quests-service.luau` (QuestService
  through the harness: coins and daily progress, completion once, claim validated and paid once, next-day reset),
  `tests/quests-telemetry.luau` (the three reports, live and Studio).
- Studio (`--@ devices all`): `daily` (window opens by itself, calendar and keys hold on the device, tap Claim,
  coins rise, reopened it shows day 1 claimed; captures `open`, `claimed`), `quests` (opened from the daily window,
  rows and keys hold, the Daily quest is completed and claimed with taps; captures `open`, `claimed`). Not yet run
  live.
- Test states: `/daily` (reward claimable again), `/reset` (streak back to zero; quests keep today's state).

## Live only

Retention effects, the dashboard events and multi-day streaks across real days need a published test universe;
Studio mock data resets every Play.
