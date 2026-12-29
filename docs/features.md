# Feature catalog

Every feature the starter ships, for agents who need to use, change or remove one. Each entry says what it does, where it lives, what to configure, how to test it in Studio and what only works on a published game. Architecture rules (services decide, controllers display, pure modules tested) are in [architecture.md](architecture.md); remove one with `pnpm run feature:remove <name>` (the list is `tools/features/features.json`; [architecture.md](architecture.md#features)); art and layout rules are in [assets.md](assets.md).

A feature named `X` is the folders `src/{shared,server,client}/Features/X`, `tests/Features/X` and `tests/e2e/X`; paths below are relative to them. Its menu page is `Page.luau`, its settings `Config.luau`, its packets `Packets.luau`. "Inert at 0" means an id of 0 keeps the feature present but disabled until a real Creator Dashboard id is pasted.

## Map

| Feature | Folder | Player sees | Main files | Config |
| --- | --- | --- | --- | --- |
| [Coins](#coins) | core | gold coins to pick up, counter top right | `src/server/Components/Coin.luau`, `Screens/Hud.luau` | `Config/GameConfig` `Coin` |
| [Shop](#shop) | `Shop` | Shop menu: today's deal, coin items | `ShopService/` | `Config`, items in `Inventory/Catalog` |
| [Robux offers](#robux-offers) | `Robux` | coin packs and game passes, in the Shop menu | `OfferService/`, `GamePassService`, `PurchaseService/` | `Monetization` |
| [Inventory](#inventory) | `Inventory` | owned items, Equip | `InventoryService/` | `Catalog` (`Effect`) |
| [Pets](#pets) | `Pets` | pets that follow you, Equip/Unequip in the Inventory menu | `PetService/`, `PetController` | `Config` |
| [Daily reward](#daily-reward) | `Daily` | Rewards menu, Daily tab: 7-day streak | `DailyRewardService` | `Config` |
| [Daily quests](#daily-quests) | `Quests` | Rewards menu, Quests tab: claim each once a day | `QuestService` | `Config` |
| [Playtime gifts](#playtime-gifts) | `Playtime` | Rewards menu, Gifts tab: a countdown to each gift | `PlaytimeService` | `Config` |
| [Promo codes](#promo-codes) | `Codes` | Rewards menu, Codes tab | `CodesService/` | server `Codes` |
| [Community rewards](#community-rewards) | `Community` | group reward, invite, favorite, Premium, on the Codes tab | `CommunityService` | `Config` |
| [First-minute tutorial](#first-minute-tutorial) | `Tutorial` | move, coin, equip a pet, open the shop; once per account | `TutorialService`, `Screen.luau` | `Config` |
| [Animated models](#animated-models) | `Animated` | treasure chest that opens with a prompt | shared `Rig`, `Motion`; `Components/` | part attributes `OpenAngle`, `Wave`, `Axis` |
| [Global leaderboard](#global-leaderboard) | `Leaderboard` | wooden board near the spawn, top list menu | `LeaderboardService/`, client `Components/Board` | `Config` |
| [Player list stat](#player-list-stat) | `Leaderstats` | Coins column in the player list | `LeaderstatsService` | none |
| [Badges](#badges) | `Achievements` | Roblox badges | `AchievementService` | `Badges` |
| [Settings](#settings-and-sound) | `Settings` (sound is core) | Settings menu: music, effects, graphics, reduce motion | `SettingsService`, `SettingsController`, `SoundController` | `src/shared/Config/Sounds.luau` |
| [Notifications](#notifications) | core | toasts, top and centred | `NotificationService`, `Screens/Notifications.luau`, `UI.Toasts` | none |
| [Loading screen](#loading-screen) | core | sky background and progress bar | `src/first/Loading.client.luau` | `src/first/LoadingImages.luau` (generated) |
| [Regional policy](#regional-policy) | `Shop` | random paid offers hidden where banned | `ComplianceService` | `Catalog` `Random` |
| [Translation](#translation) | core | UI in en, fr, es, pt-br | `src/shared/Utils/Locale.luau` | `assets/localization/Strings.csv` |
| [Analytics](#analytics) | core | nothing (Creator Dashboard) | `TelemetryService`, `ScreenOpened` packet | step lists in the service |
| [Premium bonus](#premium-bonus) | core, `Community` | +10% coins for Roblox Premium, Get key | `Coin.luau`, `Community/Page` | `Config/GameConfig` `PremiumBonus` |
| [Live moderation](#live-moderation) | `Moderation` | `/kick`, `/ban`, `/unban`, `/announce` for admins | `AdminService/` | server `Admins` |
| [Error reporting](#error-reporting) | `Errors` | nothing (Creator Dashboard) | `ErrorReportService/`, `ErrorController` | none |
| [Soft shutdown](#soft-shutdown) | `Shutdown` | "Updating the game" then a new server | `ShutdownService` | none |
| [Studio test commands](#studio-test-commands) | core and each feature's `Commands` | chat commands in Studio only | `DebugService/` | none |
| [Platformer (genre module)](#platformer-genre-module) | `Platformer` | grey obby course: stages, checkpoints, death, respawn at stage start | `PlatformerService/`, `PlatformerController`, `tools/platformer/` | `Config`, `Levels/Sample` |

The menus and their HUD keys (Shop, Inventory, Rewards, Settings) are `src/shared/Config/Menus.luau`; the Leaderboard menu opens from the board. How pages fill them: [architecture.md, Menus](architecture.md#menus).

## Coins

- **What:** tagged `Coin` parts in `assets/world/Coins.model.json`. Touching one on the server pays coins and hides it for `RespawnSeconds`.
- **Payout:** `src/shared/Utils/CoinReward.luau` (pure, tested): `Value` × 2 with the `DoubleCoins` pass × (1 + the friend bonus, `CommunityService:FriendBonus`, + `PremiumBonus` for Roblox Premium). The fractional part becomes a chance of one extra coin.
- **Also triggers:** economy analytics (`Gameplay`), onboarding funnel `FirstCoin`, tutorial step `FirstCoin`.
- **Test:** walk into a coin; `/pass DoubleCoins` then pick one up for 2.

## Shop

- **What:** the Shop menu: today's deal (`DailyDeal.luau`, shared so client and server agree on the price, with the real time left in the UTC day) and the coin items; `Robux` adds its coin packs and game passes below. Full rules: [features/shop.md](features/shop.md).
- **Server:** `ShopService` (`BuyItem` packet, `Purchasing.luau` pure). It checks ownership, price and the regional policy, then charges and grants in the same frame.
- **Also reports:** `TelemetryService:Purchase` once per granted purchase (coin item, developer product or game pass).
- **Config:** `Features/Inventory/Catalog.luau` items: `Id`, `Name`, `Price`, `Order`, `Icon`, `Rarity`, optional `Effect` (see Inventory) and `Random` (see Regional policy). `Config.DealDiscount` sets the discount.
- **Also triggers:** shop funnel analytics, `FirstPurchase` onboarding, badge `FirstPurchase`. `ShopService` also forwards the Shop's `ShopOpened` packet (shop funnel `Opened`, onboarding `OpenedShop`).
- **Test:** `/cash 100`, buy, `/unlock`, `/reset`. Headless `rules.luau`, `shop.luau`; scenario `shop` (four devices).

## Robux offers

- **Prompts:** a Robux key sends `PromptOffer`; `OfferService` (`Offers.luau` pure) validates it and opens the Roblox prompt.
- **Coin packs** (developer products) in `Monetization.CoinPacks`, granted by `PurchaseService/Products.luau`. The grant is followed by a saved receipt (`WaitForSave`), retried every 7 s, so a purchase is never lost or doubled.
- **Game passes** in `Monetization.GamePasses`. Ownership is cached by `GamePassService` as the `Pass_<Name>` player attribute; read it with `GamePassService:Owns(player, name)`.
- **Inert at 0:** the shop shows "Soon" and notifies.
- **Test:** headless `offers.luau`, `purchases.luau`; scenario `robux`; `/pass <Name>`.
- **Live only:** real prompts and receipts. Validate in a separate test universe ([release.md](release.md)).

## Inventory

- **What:** the Inventory menu: the player's pets first (see [Pets](#pets)), then the shop items: owned ones with Wear / Take off, the others locked with Open Shop. One item is worn at a time and saved (`Equipped`, `""` for none).
- **Server:** `InventoryService` (`Equip` packet, `Equipping.luau` pure). It mirrors the item as the `Equipped` player attribute and applies `Effect` on every spawn. `Effect.WalkSpeed` is the example (Speed Boots → 24, otherwise the place's `StarterPlayer.CharacterWalkSpeed`).
- **Add an effect:** add a field to `Effect` in the catalog type and apply it in `InventoryService.apply`. Visual accessories are not included.
- **Test:** `/unlock`, open Inventory, equip Speed Boots, check `Humanoid.WalkSpeed`.

## Pets

- **What:** collect pets, equip up to `EquipSlots` (3) out of an inventory of `Capacity` (50) copies; equipped pets follow their player, seen by everyone. A starter Pup is granted and equipped once on the first join. Full rules: [features/pets.md](features/pets.md).
- **Server:** `PetService:Grant(player, id)` is the collect API for rewards, eggs and quests (returns `ok, reason`); the `EquipPet(id, on)` packet equips or unequips one copy; the team is the `EquippedPets` player attribute. Saved in `PlayerData.Pets`.
- **Client:** `PetController` builds followers for every player from the attribute (models from `ReplicatedStorage.Features.Pets.Models`, else primitive placeholders) and moves them with living motion ([features/pets.md](features/pets.md)).
- **Test:** headless `tests/Features/Pets/pets.luau`, `tests/Features/Pets/pets-service.luau`, `tests/Features/Pets/pets-living.luau`; scenarios `inventory` (four devices), `pet-follow` and `pet-closeup`.
- **Live only:** other players seeing your pets (multi-client) and saving across rejoins (DataStores).

## Daily reward

- **What:** the Daily tab of Rewards; the menu opens by itself on it when a reward is waiting. One card per day (claimed ones checked, today put forward, later ones locked), the last the big prize; the Claim key is in the footer. It pays `Config.Rewards[day]`. Missing a day restarts the streak.
- **Server:** `DailyRewardService` (`ClaimDaily`, server clock, `Rules.luau` pure). It also awards badge `Streak7` at 7 days and reports `DailyClaimed`.
- **Test:** `/daily` makes it claimable again with the streak continuing. Headless: `tests/Features/Daily/daily-reward-service.luau`; scenario `daily`. Details: [features/daily-and-quests.md](features/daily-and-quests.md).

## Daily quests

- **What:** the Quests tab of Rewards: the time to the next reset, then one row per `Config.luau` quest with its progress, reward and a Claim key lit when done. Every quest resets at midnight UTC.
- **Server:** `QuestService` (`ClaimQuest`, server clock, `Rules.luau` pure). Progress comes from data changes (coins earned, the daily claim) and a minute tick; `QuestService:Progress(player, kind, amount)` adds a game's own kinds. Completions and claims go to `TelemetryService`.
- **Data:** `PlayerData.Quests` (`Day`, `Progress`, `Claimed`).
- **Test:** headless `tests/Features/Quests/quests*.luau`; scenario `quests`. Details: [features/daily-and-quests.md](features/daily-and-quests.md).

## First-minute tutorial

- **What:** a card at the top of the screen and a gold arrow walk a new player through move, grab a coin (a gold beam leads to it), equip a pet in Items (a second Pup is given when every pet already follows) and open the shop, then pay 25 coins once. A returning player never sees it again. Kit-built on `UI.Guide`.
- **Server:** `TutorialService` decides each step (walk distance, coin pickup via `Reached`, one more pet following, `ShopOpened`), saves it in `PlayerData.Tutorial` (`Done` at the end), pays the coin reward once at the last server-observed step (never on the client-reported `ShopOpened`, `Rewarded`) and publishes the `TutorialStep` attribute; funnel steps go through `TelemetryService:Onboarding`.
- **Test:** `/reset` starts it over. Headless `tests/Features/Tutorial/tutorial.luau`, `tests/Features/Tutorial/tutorial-guide.luau`; scenario `tutorial` (four devices). Details: [features/tutorial.md](features/tutorial.md).

## Promo codes

- **What:** the Codes tab of Rewards: a text field and a Redeem key. Codes are case-insensitive, used once per player, and may expire. Expired and unknown codes give the same answer, so guessing reveals nothing.
- **Config:** `src/server/Features/Codes/Codes.luau` (server-only, so clients cannot read unreleased codes): `CODE = { Coins = n, Expires = unixTime or 0 }`.
- **Server:** `CodesService` (`RedeemCode`, limited to 3 per 10 s; `Redeeming.luau` pure). It records `Redeemed["Code_<CODE>"]` in the same frame as the coins.
- **Test:** type `welcome` (+50), then again ("already used"); headless `rules.luau`; scenario `codes`.

## Community rewards

- **Group reward:** a one-time `GroupReward` for members of `Config.GroupId` (`ClaimGroupReward`, recorded as `Redeemed.Social_Group`). Membership is read from `GroupService` (not cached), so joining mid-session works. The row is hidden while `GroupId` is 0.
- **Friend bonus:** `CommunityService` keeps the `FriendsInServer` player attribute up to date. Coins pay +`FriendBonus` per friend, up to `MaxFriends`. The Invite row shows the current bonus and opens the Roblox invite prompt.
- **Favorite:** the Favorite button only. There is no automatic prompt: Roblox cannot tell whether the game is already a favorite, so one would nag (published games only).
- **Live only:** group membership, invites and favorites need a published game.

## Animated models

- **What:** an AI-generated chest (`assets/world/Chest.model.json`, tags `Rig` and `Openable`) whose lid opens when a player holds E, for everyone, then closes after 3 s. No animation asset: code rotates the joints.
- **Server:** `Components/Rig.luau` joins each part of a `Rig` model to its root with a `Motor6D` (shared `Rig.luau`; an `Attachment` named `Pivot` sets the hinge). `Components/Openable.luau` adds the prompt (at the `PromptPoint` attachment) and owns the model attribute `Open`; model attributes `ActionText`, `AutoClose` (0 = stays open). Reward on open: listen to `GetAttributeChangedSignal("Open")`.
- **Client:** `Components/Motion.luau` springs each joint toward its part's `OpenAngle` while `Open` is true and adds an endless `Wave` swing (`WaveSpeed`, `WavePhase`, `Axis`). Curves are pure in the shared `Motion.luau` (tested).
- **Make another:** skill `roblox-motion` (generate in parts with the Studio MCP, pivots, model.json).
- **Test:** walk to the chest beside the spawn, hold E: the lid springs open and closes after 3 s.

## Global leaderboard

- **What:** a wooden board (`assets/world/Leaderboard.model.json`, tag `Leaderboard`) beside the spawn. It shows the top 10 of `Config.Stat` with gold, silver and bronze medals.
- **Server:** `LeaderboardService` writes each player's stat to an OrderedDataStore (only when it changed) and reads the top every `RefreshSeconds`, plus a final write when a player leaves or the server shuts down. It publishes JSON in the `Leaderboard` attribute of ReplicatedStorage. `Ranking.luau` (pure) merges live values over stored ones. Names are usernames; clients read the list with the shared `Published.luau`.
- **Client:** `Components/Board.luau` renders any tagged board, so you can place several, and adds a `View all` prompt that opens the Leaderboard menu (the player's own rank first, then the top list). Each player's rank is the `LeaderboardRank` attribute.
- **Test:** headless `tests/Features/Leaderboard/leaderboard.luau`; scenario `leaderboard` (four devices). Details: [features/leaderboard-and-notifications.md](features/leaderboard-and-notifications.md).
- **Studio:** without API access it shows this server's players only and stops calling the DataStore.

## Player list stat

`LeaderstatsService` mirrors `Cash` as the `Coins` leaderstat through `DataService.Changed`.

## Badges

- **What:** `AchievementService:Award(player, name)` for Welcome (on load), FirstPurchase and Streak7. It never yields and retries on the next trigger if Roblox fails.
- **Inert at 0:** `Badges.luau`. In Studio it prints `[AchievementService] <name> earned (no badge id yet)`.
- **Add one:** add the name to `Badges.luau` and call `Award` where it is earned.

## Settings and sound

- **Settings:** the Settings menu, two tabs, Audio and Display, one row per setting. Music and Effects have a less and a more key, by 25%; Graphics (High, Low: no global shadows or Lighting post-effects) and Reduce motion (Off, On: kit motion lands at once) have one key per option. All go through `SetSetting` and `PlayerData.CleanSetting` and are saved in `PlayerData.Settings`; toggles are 0 or 1 and applied by `SettingsController`. The row shows the server's stored value, never an optimistic one. Details: [features/settings.md](features/settings.md); scenario `settings`.
- **Sound:** `SoundController` plays `Sounds.Music` in a loop and `PlaySfx(name)` for Click, Coin, Purchase, Reward, Error and Open. Two SoundGroups follow the saved volumes.
- **Sound ids:** Creator Store audio verified in Studio (`IsLoaded`, measured length) with the `roblox-sfx` skill; licences are in `assets/catalog.json`. Never invent ids; empty ids are silent.

## Notifications

`NotificationService:Send(player, text, kind?)` on the server, `context.Notify(text, kind?)` in pages. The kind is its colour and icon (`Theme.Notice`): `Info` (default), `Good`, `Reward`, `Win`, `Bad`; the answer to a page's `Request` picks its own. The result of something the player asked for in a menu is told by the page (the `reply` of `Request`), never by the service too; services send what nobody asked for. `Screens/Notifications.luau` shows each text with the kit's `UI.Toasts` for 3 s: at the top, centred, clear of the thumbstick, the Jump button and the HUD keys (`Layout.Toast`, pure); one at a time, those that come together follow each other (1.4 s each while others wait, 3 waiting at most). Use toasts for feedback instead of message labels. Tests: headless `tests/notifications.luau`, scenario `notifications`. Details: [features/leaderboard-and-notifications.md](features/leaderboard-and-notifications.md).

## Loading screen

Built in code in ReplicatedFirst (it runs before anything else replicates): a tropical sky, "Loading..." and a bar that fills while waiting. It hides when `AppController` sets the `ClientReady` attribute (data loaded), or after 20 s. Its image ids come from the generated `src/first/LoadingImages.luau`.

## Regional policy

`ComplianceService` reads `PolicyService` per player and sets the `PolicyLoaded` and `PaidRandomItemsRestricted` attributes. If the lookup fails, the player is treated as restricted. Catalog items with `Random = true` (paid loot boxes) are hidden by the shop and refused by `ShopService` unless allowed. Mark every paid random reward this way.

## Translation

- **Static text:** GUI text matching a `Source` in `assets/localization/Strings.csv` (LocalizationTable `Strings` in LocalizationService) is translated for en, fr, es and pt-br: by the UI kit for every word it shows (`UIController` gives it `Locale.Text` and `Locale.Upper`), by Roblox elsewhere.
- **Dynamic text:** `Locale.Format(player?, key, args, "English {1}")`, with keys in the CSV. It never yields: until `Locale.Prepare(player)` has loaded the translator it returns the English fallback. Examples: `DailyPreview`, `DayLabel`, `FriendsBonus`.
- **Server text:** `NotificationService` prepares every player's translator, so server code can send `Locale.Format(player, key, args, fallback)`. The examples' notifications are still plain English.
- **Test:** Studio, Test tab, test language/region.

## Analytics

`TelemetryService` is the one reporting module. The core reports sessions (duration and departure point: last screen, stage and onboarding step), every screen `UIController` opens, stages, the onboarding funnel (Joined, FirstCoin, OpenedShop, FirstPurchase, and the tutorial's Moved, EquippedPet, TutorialDone), purchases and the coin economy (every source and sink). Features report their own events through `:Custom` and `:Funnel`: `DailyClaimed`, `QuestCompleted`, `QuestClaimed`, `ScriptError`, the `Shop` funnel. In Studio events print as `[Analytics] ...`; in a published game they appear in the Creator Dashboard.

- Files: `src/server/Services/TelemetryService.luau`, `ScreenOpened` in `src/shared/Packets.luau`, the `Open` path of `UIController/init.luau`.
- Tests: `tests/telemetry.luau` (headless), `tests/e2e/analytics-session.luau` (Studio: session start, `screen Hud`, session end after a kick).
- Live only: the dashboard itself (published servers only).
- Details: [features/analytics.md](features/analytics.md) and [architecture.md](architecture.md#analytics).

## Platformer (genre module)

An omittable obby module: stages built from level data, checkpoints, death below `KillY` or on hazards, respawn at the start of the current stage. Like every feature the core never names it; it depends on the core one way (`NotificationService`, `TelemetryService:StageReached`).

- Files: `src/shared/Features/Platformer/` (Config, Stages, Reach, Levels), `src/server/Features/Platformer/PlatformerService/` (init, Greybox), `src/client/Features/Platformer/PlatformerController.luau`, `tools/platformer/` (offline check and Plans).
- Commands: `pnpm run level:prove [level] [out]` (every jump reachable, Plans SVGs into `build/plans/`), `pnpm run feature:removable Platformer` (the core passes `check` with the module removed).
- Tests: `tests/Features/Platformer/platformer.luau`, `tests/Features/Platformer/platformer-service.luau`, `_impossible.luau` its failing fixture (headless); scenarios `stage-play-*` and `level-final`.
- Remove: `pnpm run feature:remove Platformer`.
- Details: [features/platformer.md](features/platformer.md).

## Playtime gifts

- **What:** the Gifts tab of Rewards: one row per gift (5, 15, 30 minutes of this session by default), the next one counting down to its Claim key. Each gift is claimed once per session, in order.
- **Server:** `PlaytimeService` sets `SessionStart` (server time) and `GiftsClaimed` attributes and pays on `ClaimPlaytimeGift` after re-checking the time with `Rules.luau` (pure, shared with the page).
- **Config:** `Config.luau` (`Minutes`, `Coins`).
- **Test:** scenario `gifts`; from the server command bar, lower `SessionStart` by 301 to unlock the first gift.

## Premium bonus

Roblox Premium members get `GameConfig.PremiumBonus` (+10%) on coins, and Roblox pays the game more for Premium playtime. The Codes tab of Rewards shows the bonus with a Get key (`PromptPremiumPurchase`) or Active.

## Live moderation

- **Who:** `src/server/Features/Moderation/Admins.luau` (`UserIds`, or `GroupId` + `MinRank` read from `GroupService` roles), plus the place owner (rank 255 in the owning group for group games). In Studio everyone is admin. A failed group lookup is retried on the next command instead of locking the admin out.
- **Commands** (live servers too, hidden from autocomplete, checked on the server each time):

| Command | Effect |
| --- | --- |
| `/kick <player> [reason]` | remove from this server |
| `/ban <player> <30m\|12h\|7d\|perm> [reason]` | Roblox ban for the whole universe (`Players:BanAsync`, alt accounts included) |
| `/unban <userId>` | lift a ban |
| `/announce <text>` | toast to everyone in the server, filtered by Roblox, once a minute per admin |

- Players are matched by exact username first, then by a display name or a prefix only one player has (`Moderation.luau`, tested). Actions are printed to the server log.
- **Live only:** bans need a published game; Roblox shows the ban reason to the player.

## Error reporting

`ErrorReportService` catches server errors (`ScriptContext.Error`) and client errors (forwarded by `ErrorController` through `ReportError`, rate limited). It groups them by a short key without numbers (`Errors.luau`) and logs each distinct error at most once a minute as the custom event `ScriptError` (fields: side, key). In Studio they print as `[Analytics] ScriptError 1 <side> <key>`. Roblox's own Error Report in the Creator Dashboard complements it.

## Soft shutdown

When Roblox shuts servers down for an update, `ShutdownService` shows "Updating the game" and teleports everyone (if teleports are disabled, as in moderation shutdowns, the server just closes) to a temporary reserved server, which sends them back to a fresh public server after 8 seconds (tried again every 15 while someone is still there), instead of disconnecting them. Data is saved by the normal leave path. Studio, empty servers and private or reserved servers (VIP servers, matches) close normally. Live only: test by publishing an update to the test universe while connected.

## Studio test commands

Chat commands (each feature's are in its `Commands.luau`) exist only when `RunService:IsStudio()`. They need `TextChatService.ChatVersion = TextChatService`, which the project sets; reopen a freshly built place after changing it.

| Command | Effect |
| --- | --- |
| `/cash <n>` | add or remove coins |
| `/reset` | coins, inventory, equipped item, redeemed codes, daily streak, tutorial and pets (the starter pet is granted again on the next join) back to zero |
| `/pet <id>` | collect one pet (through `PetService:Grant`) |
| `/unlock` | own every shop item |
| `/daily` | daily reward claimable again |
| `/pass <Name>` | toggle a game pass for this session |
| `/notify <text>` | show a toast |

The live moderation commands (`/kick`, `/ban`, `/unban`, `/announce`) also work in Studio, where everyone is admin.

Agents type them through `user_keyboard_input`. If synthetic chat input does not reach the bar, `TextChannels.RBXGeneral:SendAsync("/unlock")` from the client in `task.spawn` works.

## Illustrated art kits

The images in `assets/source/ui/{shop,social,icons,plates}/` (`manifest.json` and `roblox-ids.json` per kit) are where `Theme.Icon`, the loading screen and the world board get their art. `assets/source/ui/shop/build_ui.py` generates `assets/world/Leaderboard.model.json` and `src/first/LoadingImages.luau`: edit the builder, never the outputs. `pnpm run check` fails if a model uses an image id no kit records. Menus need no art work: the kit draws them from `Theme.Art` ([design-system.md](design-system.md)).

## What only a published game can prove

Real DataStore saves, the cross-server leaderboard, Robux prompts and receipts, badges, group reward, invites, favorites, Premium prompts, bans, soft shutdown, regional policy for real players and analytics dashboards. Use a separate test universe and the checklist in [release.md](release.md).
