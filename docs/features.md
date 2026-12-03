# Feature catalog

Every feature the starter ships, for agents who need to use, change or remove one. Each entry says what it does, where it lives, what to configure, how to test it in Studio and what only works on a published game. Architecture rules (services decide, controllers display, pure modules tested) are in [architecture.md](architecture.md); remove one with `pnpm run feature:remove <name>` (the list is `tools/features/features.json`; [architecture.md](architecture.md#example-features)); art and layout rules are in [assets.md](assets.md).

Conventions used below: **Server** files are under `src/server`, **Client** under `src/client`, **Shared** under `src/shared`. "Inert at 0" means an id of 0 keeps the feature present but disabled until a real Creator Dashboard id is pasted.

## Map

| Feature | Player sees | Main files | Config |
| --- | --- | --- | --- |
| [Coins](#coins) | gold coins to pick up, counter top-centre | `Components/Coin.luau`, `Screens/Hud.luau` | `GameConfig.Coin` |
| [Shop](#shop) | Shop menu: today's deal, coin items, Robux packs, game passes | `ShopService/`, `Screens/Shop.luau` | `Config/ShopCatalog.luau`, `Config/Monetization.luau` |
| [Robux offers](#robux-offers) | coin packs and game passes | `GamePassService`, `PurchaseService/` | `Config/Monetization.luau` |
| [Inventory](#inventory) | owned items, Equip | `InventoryService/`, `Screens/Inventory.luau` | `ShopCatalog` `Effect` |
| [Pets](#pets) | pets that follow you, Equip/Unequip in Inventory | `PetService/`, `PetController`, `src/shared/Pets/`, `Screens/Inventory.luau` | `Pets/Config.luau` |
| [Daily reward](#daily-reward) | 7-day streak window | `DailyRewardService`, `Screens/DailyReward.luau` | `GameConfig.DailyRewards` |
| [Daily quests](#daily-quests) | Quests window: a few quests a day, claim each once | `QuestService`, `Screens/Quests.luau` | `Config/Quests.luau` |
| [First-minute tutorial](#first-minute-tutorial) | move, coin, equip a pet, open the shop; once per account | `TutorialService`, `Screens/Tutorial.luau` | `Config/Tutorial.luau` |
| [Rewards: codes](#promo-codes) | code box | `CodesService/`, `Screens/Rewards.luau` | `src/server/Config/Codes.luau` |
| [Rewards: community](#community-rewards) | group reward, invite, favorite, friend bonus | `CommunityService`, `Screens/Rewards.luau` | `GameConfig.Community` |
| [Animated models](#animated-models) | treasure chest that opens with a prompt | `Utils/Rig.luau`, `Components/Rig.luau`, `Components/Openable.luau`, client `Components/Motion.luau` | part attributes `OpenAngle`, `Wave`, `Axis` |
| [Global leaderboard](#global-leaderboard) | wooden board near the spawn, top list menu | `LeaderboardService/`, `Components/Leaderboard.luau`, `Screens/Leaderboard.luau` | `GameConfig.Leaderboard` |
| [Player list stat](#player-list-stat) | Coins column in the player list | `LeaderstatsService` | none |
| [Badges](#badges) | Roblox badges | `AchievementService` | `Config/Badges.luau` |
| [Settings and sound](#settings-and-sound) | Settings menu: music, effects, graphics, reduce motion | `SettingsService`, `Screens/Settings.luau`, `SettingsController`, `SoundController` | `Config/Sounds.luau` |
| [Notifications](#notifications) | toasts low on screen, clear of the touch controls | `NotificationService`, `Screens/Notifications.luau`, `UI.Toasts` | none |
| [Loading screen](#loading-screen) | sky background and progress bar | `src/first/Loading.client.luau` | `src/first/LoadingImages.luau` (generated) |
| [Regional policy](#regional-policy) | random paid offers hidden where banned | `ComplianceService` | `ShopCatalog` `Random` |
| [Translation](#translation) | UI in en, fr, es, pt-br | `Utils/Locale.luau` | `assets/localization/Strings.csv` |
| [Screen fitting](#screen-fitting) | UI sized for phone to big monitor | `UIController/DeviceScale.luau` | `DesignWidth`/`DesignHeight` attributes |
| [Analytics](#analytics) | nothing (Creator Dashboard) | `TelemetryService`, `ScreenOpened` packet from `UIController` | step lists and `SCREENS` in the service |
| [Playtime gifts](#playtime-gifts) | gift button with countdown above the dock | `PlaytimeService`, `Screens/Hud.luau` | `GameConfig.PlaytimeGifts` |
| [Premium bonus](#premium-bonus) | +10% coins for Roblox Premium, Get button | `Coin.luau`, `Screens/Rewards.luau` | `GameConfig.PremiumBonus` |
| [Live moderation](#live-moderation) | `/kick`, `/ban`, `/unban`, `/announce` for admins | `AdminService/` | `src/server/Config/Admins.luau` |
| [Error reporting](#error-reporting) | nothing (Creator Dashboard) | `ErrorReportService/`, `AppController` | none |
| [Soft shutdown](#soft-shutdown) | "Updating the game" then a new server | `ShutdownService` | none |
| [Studio test commands](#studio-test-commands) | chat commands in Studio only | `DebugService/` | none |
| [Illustrated UI kit](#illustrated-ui-kit) | every window's art | `assets/source/ui/*`, `build_ui.py` | `roblox-ids.json` per kit |
| [Platformer (genre module)](#platformer-genre-module) | grey obby course: stages, checkpoints, death, respawn at stage start | `PlatformerService/`, `PlatformerController`, `src/shared/Platformer/`, `tools/platformer/` | `Platformer/Config.luau`, `Platformer/Levels/Sample.luau` |

The Hud dock on the right opens Shop, Inventory, Daily, Rewards and Settings (`Screens/Hud.luau`, `BUTTONS`); the playtime gift button sits above it.

## Coins

- **What:** tagged `Coin` parts in `assets/world/Coins.model.json`. Touching one on the server pays coins and hides it for `RespawnSeconds`.
- **Payout:** `Utils/CoinReward.luau` (pure, tested): `Value` × 2 with the `DoubleCoins` pass × (1 + 10% per friend in the server, max 3, + `PremiumBonus` for Roblox Premium). The fractional part becomes a chance of one extra coin.
- **Also triggers:** economy analytics (`Gameplay`), onboarding funnel `FirstCoin`, tutorial step `FirstCoin`.
- **Test:** walk into a coin; `/pass DoubleCoins` then pick one up for 2.

## Shop

- **What:** a kit Shell menu (`Screens/Shop.luau`) with one section per kind of offer in one scrolling body: today's deal (`Utils/DailyDeal.luau`, shared so client and server agree on the price, with the real time left in the UTC day), coin items, Robux coin packs and game passes. Full rules: [features/shop.md](features/shop.md).
- **Server:** `ShopService` (`BuyItem` packet, `Purchasing.luau` pure; `PromptOffer` packet, `Offers.luau` pure). It checks ownership, price and the regional policy, then charges and grants in the same frame; a Robux key only asks the server to show the Roblox prompt.
- **Also reports:** `TelemetryService:Purchase` once per granted purchase (coin item, developer product or game pass).
- **Config:** `Config/ShopCatalog.luau` items: `Id`, `Name`, `Price`, `Order`, `Icon`, `Rarity`, optional `Effect` (see Inventory) and `Random` (see Regional policy). `GameConfig.ShopDealDiscount` sets the discount.
- **Also triggers:** shop funnel analytics, `FirstPurchase` onboarding, badge `FirstPurchase`. `ShopService` also forwards the Shop's `ShopOpened` packet (shop funnel `Opened`, onboarding `OpenedShop`).
- **Test:** `/cash 100`, buy, `/unlock`, `/reset`. Headless `tests/shop.luau`, `tests/purchases.luau`; scenario `shop` (four devices).

## Robux offers

- **Coin packs** (developer products) in `Monetization.CoinPacks`, granted by `PurchaseService/Products.luau`. The grant is followed by a saved receipt (`WaitForSave`), retried every 7 s, so a purchase is never lost or doubled.
- **Game passes** in `Monetization.GamePasses`. Ownership is cached by `GamePassService` as the `Pass_<Name>` player attribute; read it with `GamePassService:Owns(player, name)`.
- **Inert at 0:** the shop shows "Soon" and notifies.
- **Live only:** real prompts and receipts. Validate in a separate test universe ([release.md](release.md)).

## Inventory

- **What:** a kit Shell menu (`Screens/Inventory.luau`): the player's pets first (see [Pets](#pets)), then owned shop items with Equip / Equipped. One item is equipped at a time and saved (`PlayerData.Equipped`, `""` for none).
- **Server:** `InventoryService` (`Equip` packet, `Equipping.luau` pure). It mirrors the item as the `Equipped` player attribute and applies `Effect` on every spawn. `Effect.WalkSpeed` is the example (Speed Boots → 24, default `GameConfig.WalkSpeed`).
- **Add an effect:** add a field to `Effect` in the catalog type and apply it in `InventoryService.apply`. Visual accessories are not included.
- **Test:** `/unlock`, open Inventory, equip Speed Boots, check `Humanoid.WalkSpeed`.

## Pets

- **What:** collect pets, equip up to `EquipSlots` (3) out of an inventory of `Capacity` (50) copies; equipped pets follow their player, seen by everyone. A starter Pup is granted and equipped once on the first join. Full rules: [features/pets.md](features/pets.md).
- **Server:** `PetService:Grant(player, id)` is the collect API for rewards, eggs and quests (returns `ok, reason`); the `EquipPet(id, on)` packet equips or unequips one copy; the team is the `EquippedPets` player attribute. Saved in `PlayerData.Pets`.
- **Client:** `PetController` builds followers for every player from the attribute (models from `ReplicatedStorage.Pets.Models`, else primitive placeholders) and moves them with living motion ([features/pets.md](features/pets.md)).
- **Test:** headless `tests/pets.luau`, `tests/pets-service.luau`, `tests/pets-living.luau`; scenarios `inventory` (four devices), `pet-follow` and `pet-closeup`.
- **Live only:** other players seeing your pets (multi-client) and saving across rejoins (DataStores).

## Daily reward

- **What:** a kit Shell window that opens by itself when a reward is waiting. A streak row, then one calendar row per day (claimed with a check, today with the Claim key, later days locked), then a row opening Daily quests. It pays `GameConfig.DailyRewards[day]`. Missing a day restarts the streak.
- **Server:** `DailyRewardService` (`ClaimDaily`, server clock, `Utils/DailyReward.luau` pure). It also awards badge `Streak7` at 7 days and reports `TelemetryService:DailyClaimed`.
- **Test:** `/daily` makes it claimable again with the streak continuing. Headless: `tests/daily-reward-service.luau`; Studio: `tests/e2e/daily.luau`. Details: [features/daily-and-quests.md](features/daily-and-quests.md).

## Daily quests

- **What:** the Quests window (from the daily reward window's Quests key): the time to the next reset, then one row per `Config/Quests.luau` quest with its progress, reward and a Claim key lit when done. Every quest resets at midnight UTC.
- **Server:** `QuestService` (`ClaimQuest`, server clock, `Utils/DailyQuests.luau` pure). Progress comes from data changes (coins earned, the daily claim) and a minute tick; `QuestService:Progress(player, kind, amount)` adds a game's own kinds. Completions and claims go to `TelemetryService`.
- **Data:** `PlayerData.Quests` (`Day`, `Progress`, `Claimed`).
- **Test:** headless `tests/quests*.luau`; Studio `tests/e2e/quests.luau`. Details: [features/daily-and-quests.md](features/daily-and-quests.md).

## First-minute tutorial

- **What:** a card low on the screen and a gold arrow walk a new player through move, grab a coin (a gold beam leads to it), equip a pet in Items (a second Pup is given when every pet already follows) and open the shop, then pay 25 coins once. A returning player never sees it again. Kit-built on `UI.Guide`.
- **Server:** `TutorialService` decides each step (walk distance, coin pickup via `Reached`, one more pet following, `ShopOpened`), saves it in `PlayerData.Tutorial` (`Done` at the end), pays the coin reward once at the last server-observed step (never on the client-reported `ShopOpened`, `Rewarded`) and publishes the `TutorialStep` attribute; funnel steps go through `TelemetryService:Onboarding`.
- **Test:** `/reset` starts it over. Headless `tests/tutorial.luau`, `tests/tutorial-guide.luau`; scenario `tutorial` (four devices). Details: [features/tutorial.md](features/tutorial.md).

## Promo codes

- **What:** the code box in Rewards. Codes are case-insensitive, used once per player, and may expire. Expired and unknown codes give the same answer, so guessing reveals nothing.
- **Config:** `src/server/Config/Codes.luau` (server-only, so clients cannot read unreleased codes): `CODE = { Coins = n, Expires = unixTime or 0 }`.
- **Server:** `CodesService` (`RedeemCode`, limited to 3 per 10 s; `Redeeming.luau` pure). It records `Redeemed["Code_<CODE>"]` in the same frame as the coins.
- **Test:** type `welcome` (+50), then again ("already used").

## Community rewards

- **Group reward:** a one-time `GroupReward` for members of `GameConfig.Community.GroupId` (`ClaimGroupReward`, recorded as `Redeemed.Social_Group`). Membership is read from `GroupService` (not cached), so joining mid-session works. The row is hidden while `GroupId` is 0.
- **Friend bonus:** `CommunityService` keeps the `FriendsInServer` player attribute up to date. Coins pay +`FriendBonus` per friend, up to `MaxFriends`. The Invite row shows the current bonus and opens the Roblox invite prompt.
- **Favorite:** the Favorite button only. There is no automatic prompt: Roblox cannot tell whether the game is already a favorite, so one would nag (published games only).
- **Live only:** group membership, invites and favorites need a published game.

## Animated models

- **What:** an AI-generated chest (`assets/world/Chest.model.json`, tags `Rig` and `Openable`) whose lid opens when a player holds E, for everyone, then closes after 3 s. No animation asset: code rotates the joints.
- **Server:** `Components/Rig.luau` joins each part of a `Rig` model to its root with a `Motor6D` (`Utils/Rig.luau`; an `Attachment` named `Pivot` sets the hinge). `Components/Openable.luau` adds the prompt (at the `PromptPoint` attachment) and owns the model attribute `Open`; model attributes `ActionText`, `AutoClose` (0 = stays open). Reward on open: listen to `GetAttributeChangedSignal("Open")`.
- **Client:** `Components/Motion.luau` springs each joint toward its part's `OpenAngle` while `Open` is true and adds an endless `Wave` swing (`WaveSpeed`, `WavePhase`, `Axis`). Curves are pure in `Utils/Motion.luau` (tested).
- **Make another:** skill `roblox-motion` (generate in parts with the Studio MCP, pivots, model.json).
- **Test:** walk to the chest beside the spawn, hold E: the lid springs open and closes after 3 s.

## Global leaderboard

- **What:** a wooden board (`assets/world/Leaderboard.model.json`, tag `Leaderboard`) beside the spawn. It shows the top 10 of `GameConfig.Leaderboard.Stat` with gold, silver and bronze medals.
- **Server:** `LeaderboardService` writes each player's stat to an OrderedDataStore (only when it changed) and reads the top every `RefreshSeconds`, plus a final write when a player leaves or the server shuts down. It publishes JSON in the `Leaderboard` attribute of ReplicatedStorage. `Ranking.luau` (pure) merges live values over stored ones. Names are usernames.
- **Client:** `Components/Leaderboard.luau` renders any tagged board, so you can place several, and adds a `View all` prompt that opens the `Screens/Leaderboard.luau` kit menu (the player's own rank first, then the top list). Each player's rank is the `LeaderboardRank` attribute.
- **Test:** headless `tests/leaderboard.luau`; scenario `leaderboard` (four devices). Details: [features/leaderboard-and-notifications.md](features/leaderboard-and-notifications.md).
- **Studio:** without API access it shows this server's players only and stops calling the DataStore.

## Player list stat

`LeaderstatsService` mirrors `Cash` as the `Coins` leaderstat through `DataService.Changed`.

## Badges

- **What:** `AchievementService:Award(player, name)` for Welcome (on load), FirstPurchase and Streak7. It never yields and retries on the next trigger if Roblox fails.
- **Inert at 0:** `Config/Badges.luau`. In Studio it prints `[AchievementService] <name> earned (no badge id yet)`.
- **Add one:** add the name to `Config/Badges.luau` and call `Award` where it is earned.

## Settings and sound

- **Settings:** a kit Shell menu (`Screens/Settings.luau`), one row per setting with one `Change` key: Music and Effects step Off, 25%, 50%, 75%, 100% and wrap; Graphics High / Low (Low: no global shadows or Lighting post-effects); Reduce motion Off / On (kit motion lands at once). All go through `SetSetting` and `PlayerData.CleanSetting` and are saved in `PlayerData.Settings`; toggles are 0 or 1 and applied by `SettingsController`. The key shows the server's stored value, never an optimistic one. Details: [features/settings.md](features/settings.md); scenario `settings`.
- **Sound:** `SoundController` plays `Sounds.Music` in a loop and `PlaySfx(name)` for Click, Coin, Purchase, Reward, Error and Open. Two SoundGroups follow the saved volumes.
- **Sound ids:** Creator Store audio verified in Studio (`IsLoaded`, measured length) with the `roblox-sfx` skill; licences are in `assets/catalog.json`. Never invent ids; empty ids are silent.

## Notifications

`NotificationService:Send(player, text)` on the server, `context.Notify(text)` in screens. `Screens/Notifications.luau` shows each text with the kit's `UI.Toasts` stack for 3 s: low on the screen, clear of the thumbstick, the Jump button and the HUD keys (`Layout.Toasts`, pure); at most 4 at once, 2 on phones. Use toasts for feedback instead of per-screen message labels. Tests: headless `tests/notifications.luau`, scenario `notifications`. Details: [features/leaderboard-and-notifications.md](features/leaderboard-and-notifications.md).

## Loading screen

Built in code in ReplicatedFirst (it runs before StarterGui replicates): a tropical sky, "Loading..." and a bar that fills while waiting. It hides when `AppController` sets the `ClientReady` attribute (data loaded), or after 20 s. Its image ids come from the generated `src/first/LoadingImages.luau`.

## Regional policy

`ComplianceService` reads `PolicyService` per player and sets the `PolicyLoaded` and `PaidRandomItemsRestricted` attributes. If the lookup fails, the player is treated as restricted. Catalog items with `Random = true` (paid loot boxes) are hidden by the shop and refused by `ShopService` unless allowed. Mark every paid random reward this way.

## Translation

- **Static text:** GUI text matching a `Source` in `assets/localization/Strings.csv` (LocalizationTable `Strings` in LocalizationService) is translated by Roblox for en, fr, es and pt-br.
- **Dynamic text:** `Locale.Format(player?, key, args, "English {1}")`, with keys in the CSV. It never yields: until `Locale.Prepare(player)` has loaded the translator it returns the English fallback. Examples: `DailyPreview`, `DayLabel`, `FriendsBonus`.
- **Server text:** `NotificationService` prepares every player's translator, so server code can send `Locale.Format(player, key, args, fallback)`. The examples' notifications are still plain English.
- **Test:** Studio, Test tab, test language/region.

## Screen fitting

Kit screens (Hud, Shop, Inventory, Daily reward, Quests, Settings, Leaderboard, Notifications, Tutorial) fit themselves: `UI.Root` re-lays them out on every resize ([design-system.md](design-system.md)). The older illustrated window (Rewards) has a fixed design size in pixels: its `DeviceScale` UIScale carries `DesignWidth`/`DesignHeight` attributes, and `UIController/DeviceScale.luau` scales it to fit the viewport, between 0.5 (phones) and 1.3 (big monitors and Retina windows). Open animations ease toward the `Fitted` attribute, never toward 1.

- **New menu:** build it on the kit Shell; its model is an empty ScreenGui from `empty_menu()` in `build_ui.py`.
- **Test:** the Studio device emulator.

## Analytics

`TelemetryService` is the one reporting module; its feature-specific methods (`ShopStep`, `Purchase`, `DailyClaimed`, `QuestCompleted`, `QuestClaimed`, `StageReached`, `Error`) are `-- feature:` blocks that `feature:remove` strips with their feature. It covers `SessionStart` and `SessionEnd` (duration and departure point: last screen, stage and onboarding step), `ScreenOpened` (every screen `UIController` opens, sent by the `ScreenOpened` packet and checked against the `SCREENS` allowlist), `StageReached` (called by optional modules such as the platformer), the onboarding funnel (Joined, FirstCoin, OpenedShop, FirstPurchase, and the tutorial's Moved, EquippedPet, TutorialDone), the shop funnel, `Purchase` (every granted purchase: coin item, developer product, game pass), `DailyClaimed`, `QuestCompleted` and `QuestClaimed`, the coin economy (every source and sink, including codes, group reward and quests) and custom events. In Studio events print as `[Analytics] ...`; in a published game they appear in the Creator Dashboard.

- Files: `src/server/Services/TelemetryService.luau`, `ScreenOpened` in `src/shared/Packets.luau`, the `Open` path of `UIController/init.luau`.
- Tests: `tests/telemetry.luau` (headless), `tests/e2e/analytics-session.luau` (Studio: session start, `screen Hud`, session end after a kick).
- Live only: the dashboard itself (published servers only).
- Details: [features/analytics.md](features/analytics.md) and [architecture.md](architecture.md#analytics).

## Platformer (genre module)

An omittable obby module: stages built from level data, checkpoints, death below `KillY` or on hazards, respawn at the start of the current stage. The core never names it: `Registry.luau` registers `PlatformerService` and `PlatformerController` only when their files exist, and the module depends on the core one way (`NotificationService`, `TelemetryService:StageReached`).

- Files: `src/shared/Platformer/` (Config, Stages, Reach, Levels), `src/server/Services/PlatformerService/` (init, Greybox), `src/client/Controllers/PlatformerController.luau`, `tools/platformer/` (offline check and Plans).
- Commands: `pnpm run level:prove [level] [out]` (every jump reachable, Plans SVGs into `build/plans/`), `pnpm run platformer:removable` (alias of `pnpm run feature:removable platformer`: the core passes `check` with the module removed).
- Tests: `tests/platformer.luau`, `tests/platformer-service.luau`, `tests/platformer-fixture-impossible.luau` (headless). No Studio scenario yet.
- Remove: `pnpm run feature:remove platformer`.
- Details: [features/platformer.md](features/platformer.md).

## Playtime gifts

- **What:** a gift button above the dock counts down to the next gift (5, 15, 30 minutes of this session by default) and turns gold with "Claim!" when ready. Each gift is claimed once per session, in order.
- **Server:** `PlaytimeService` sets `SessionStart` (server time) and `GiftsClaimed` attributes and pays on `ClaimPlaytimeGift` after re-checking the time with `Utils/PlaytimeGifts.luau` (pure, shared with the Hud).
- **Config:** `GameConfig.PlaytimeGifts` (`Minutes`, `Coins`).
- **Test:** from the server command bar, lower `SessionStart` by 301 to unlock the first gift.

## Premium bonus

Roblox Premium members get `GameConfig.PremiumBonus` (+10%) on coins, and Roblox pays the game more for Premium playtime. The Rewards window shows the bonus with a Get button (`PromptPremiumPurchase`) or Active.

## Live moderation

- **Who:** `src/server/Config/Admins.luau` (`UserIds`, or `GroupId` + `MinRank` read from `GroupService` roles), plus the place owner (rank 255 in the owning group for group games). In Studio everyone is admin. A failed group lookup is retried on the next command instead of locking the admin out.
- **Commands** (live servers too, hidden from autocomplete, checked on the server each time):

| Command | Effect |
| --- | --- |
| `/kick <player> [reason]` | remove from this server |
| `/ban <player> <30m\|12h\|7d\|perm> [reason]` | Roblox ban for the whole universe (`Players:BanAsync`, alt accounts included) |
| `/unban <userId>` | lift a ban |
| `/announce <text>` | toast to everyone in the server |

- Players are matched by name or display name, or a unique prefix (`Moderation.luau`, tested). Actions are printed to the server log.
- **Live only:** bans need a published game; Roblox shows the ban reason to the player.

## Error reporting

`ErrorReportService` catches server errors (`ScriptContext.Error`) and client errors (forwarded by `AppController` through `ReportError`, rate limited). It groups them by a short key without numbers (`Errors.luau`) and logs each distinct error at most once a minute as the custom event `ScriptError` (fields: side, key). In Studio they print as `[Analytics] error ...`. Roblox's own Error Report in the Creator Dashboard complements it.

## Soft shutdown

When Roblox shuts servers down for an update, `ShutdownService` shows "Updating the game" and teleports everyone (if teleports are disabled, as in moderation shutdowns, the server just closes) to a temporary reserved server, which sends them back to a fresh public server after 8 seconds, instead of disconnecting them. Data is saved by the normal leave path. Studio, empty servers and private or reserved servers (VIP servers, matches) close normally. Live only: test by publishing an update to the test universe while connected.

## Studio test commands

Chat commands exist only when `RunService:IsStudio()`. They need `TextChatService.ChatVersion = TextChatService`, which the project sets; reopen a freshly built place after changing it.

| Command | Effect |
| --- | --- |
| `/cash <n>` | add or remove coins |
| `/reset` | coins, inventory, equipped item, redeemed codes, daily streak, tutorial and pets (the starter pet is granted again on the next join) back to zero |
| `/pet <id>` | collect one pet of `Pets/Config` (through `PetService:Grant`) |
| `/unlock` | own every shop item |
| `/daily` | daily reward claimable again |
| `/pass <Name>` | toggle a game pass for this session |
| `/notify <text>` | show a toast |

The live moderation commands (`/kick`, `/ban`, `/unban`, `/announce`) also work in Studio, where everyone is admin.

Agents type them through `user_keyboard_input`. If synthetic chat input does not reach the bar, `TextChannels.RBXGeneral:SendAsync("/unlock")` from the client in `task.spawn` works.

## Illustrated UI kit

- **Art kits:** generated by a delegated image model, uploaded with the Studio MCP and recorded per kit in `assets/source/ui/<kit>/` (`manifest.json`, `prompts.json`, `roblox-ids.json`, `verify.py`, `contact_sheet.png`):
  - `shop`: windows, buttons, tabs, slots, daily tiles, settings controls, dock, loading (the kit screens no longer use most of it; Rewards and the loading screen still do);
  - `promo`: discount tag, banners, VIP and premium badges, premium icons;
  - `social`: group, invite, heart, trophy, medals, backpack, input field, hint banner, board.
- **Layouts:** `assets/source/ui/shop/build_ui.py` generates `assets/ui/*.model.json` (the Rewards layout, and an empty ScreenGui for every kit screen), `assets/world/Leaderboard.model.json`, `Config/UiImages.luau` and `src/first/LoadingImages.luau`. Edit the builder, never the outputs.
- **Checks:** `pnpm run check` fails if a model uses an image id no kit records, or writes attributes with a capital `Attributes` (Rojo only reads `attributes`).
- **Motion** is deliberately calm (`UIController/Effects.luau`): a small press dip, short fades, no hover growth, no bounce, no pulsing.

## What only a published game can prove

Real DataStore saves, the cross-server leaderboard, Robux prompts and receipts, badges, group reward, invites, favorites, Premium prompts, bans, soft shutdown, regional policy for real players and analytics dashboards. Use a separate test universe and the checklist in [release.md](release.md).
