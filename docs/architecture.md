## Layout

| Files | Studio destination | Contents |
| --- | --- | --- |
| `src/server` | `ServerScriptService` | `Bootstrap.server.luau`, `Registry.luau`, `Services/`, `Data/`, `Components/` |
| `src/client` | `StarterPlayer.StarterPlayerScripts` | `Bootstrap.client.luau`, `Registry.luau`, `Controllers/`, `Components/` |
| `src/shared` | `ReplicatedStorage` | `Lifecycle`, `Packet/`, `Packets`, `Config/`, `Utils/` |
| `Packages` | `ReplicatedStorage.Packages` | Generated Wally dependencies |
| `ServerPackages` | `ServerScriptService.ServerPackages` | Generated server-only Wally dependencies |
| `vendor/Replica` | `ReplicatedStorage.ReplicaClient`, `ReplicatedStorage.ReplicaShared`, `ServerScriptService.ReplicaServer` | Vendored Replica (see Packages) |

- Edit code on disk; Rojo syncs it. Code lives directly in the service roots, with no Client/Server/Shared wrapper folders.
- Rojo owns mapped folders. Unknown children at service roots are preserved. Workspace content, UI and lighting are authored on disk where supported; see docs/assets.md for ownership and export rules.
- Tag authoring-only content in Workspace (prefab libraries, reference models, anything the game reads from a copy elsewhere) `EditorOnly`. `Bootstrap.server.luau` moves tagged instances into `ServerStorage.EditorOnly` before any system starts, so they stay editable in Studio but are never replicated to players. Never tag something code reads from Workspace.
- Server-only code (secrets, rules, data) belongs in `src/server`. Everything in `src/shared` is visible to clients.
- Put tunable constants in `src/shared/Config` as frozen tables, or in server modules if clients must not see them.
- Put pure logic in plain modules (such as `src/server/Data`) with no service dependencies.
- Keep `src/shared` tidy: its root holds only the framework (`Lifecycle`, `Packet`, `Packets`) and folders. Reusable, game-agnostic helpers used by more than one system go in `src/shared/Utils` (such as `Utils/RateLimit`), one module per helper. Server-only helpers go in `src/server/Utils`. Helpers used by a single system stay inside that system's folder.

## Example features

The starter ships small, working features that cross every layer. Copy them as patterns; replace their content per game; delete what a game does not need. Each line lists every file to touch.

| Feature | Server | Client | Data / config | Assets |
| --- | --- | --- | --- | --- |
| Coins (authoritative pickup) | `Components/Coin.luau` in `ComponentService` | `Screens/Hud.luau` | `Cash`, `GameConfig.Coin` | `world/Coins.model.json` |
| Shop (client request) | `Services/ShopService/` (`Purchasing.luau` and `Offers.luau` pure) | `Screens/Shop.luau` (kit Shell: today's deal, coin items, Robux packs, game passes; [features/shop.md](features/shop.md)) | `Inventory`, `Config/ShopCatalog.luau`, `Utils/DailyDeal.luau` (shared pure), `GameConfig.ShopDealDiscount`, `BuyItem` and `PromptOffer` packets | `ui/Shop.model.json` (empty ScreenGui) |
| Robux offers | `GamePassService`, `PurchaseService/Products.luau`, prompts from `ShopService` (`PromptOffer`), `TelemetryService:Purchase` | Shop `ProductsSection` and `PassesSection` rows | `Config/Monetization.luau` (ids, 0 = inert) | none |
| Leaderboard | `LeaderstatsService` | Roblox player list | `Cash` via `DataService.Changed` | none |
| Daily reward | `DailyRewardService` | `Screens/DailyReward.luau` (kit Shell, `QuestsButton` row) | `Daily`, `Utils/DailyReward.luau` (shared pure), `GameConfig.DailyRewards`, `ClaimDaily` | `ui/DailyReward.model.json` (empty ScreenGui) |
| Daily quests | `QuestService` (progress from data changes and a minute tick, `Progress(player, kind, amount)` for a game's kinds) | `Screens/Quests.luau` (kit Shell, opened from the daily reward window) | `Quests`, `Config/Quests.luau`, `Utils/DailyQuests.luau` (shared pure), `ClaimQuest`; [features/daily-and-quests.md](features/daily-and-quests.md) | `ui/Quests.model.json` (empty ScreenGui) |
| Settings and sound | `SettingsService` | `Screens/Settings.luau` (kit Shell, one `Change` key per row: Music, Effects, Graphics, Motion; [features/settings.md](features/settings.md)), `SoundController` | `Settings`, `PlayerData.CleanSetting`, `Config/Sounds.luau`, `SetSetting` | `ui/Settings.model.json` (empty ScreenGui) |
| Notifications | `NotificationService:Send(player, text)` | `Screens/Notifications.luau` (kit `UI.Toasts`, placed by `Layout.Toasts`), `UIController:Notify` / `context.Notify` | `Notify` packet | `ui/Notifications.model.json` (empty ScreenGui) |
| Loading screen | none | `src/first/Loading.client.luau` (ReplicatedFirst) | `ClientReady` attribute set by `AppController` | built in code |
| Inventory (equip + effects) | `Services/InventoryService/` (`Equipping.luau` pure) | `Screens/Inventory.luau` (kit Shell), Hud `InventoryButton` | `Equipped`, `ShopCatalog` `Effect`, `GameConfig.WalkSpeed`, `Equip` packet | `ui/Inventory.model.json` (empty ScreenGui) |
| Pets | `Services/PetService/` (`Grant(player, id)` collect API, starter pet once, `EquippedPets` attribute) | `Controllers/PetController.luau` (followers for every player), Pets section of `Screens/Inventory.luau` | `Pets`, `Redeemed.Pet_Starter`, `src/shared/Pets/` (Config, Rules and Follow pure), `EquipPet` packet; [features/pets.md](features/pets.md) | primitive placeholders until models land in `ReplicatedStorage.PetModels` |
| Promo codes | `Services/CodesService/` (`Redeeming.luau` pure), codes in `src/server/Config/Codes.luau` (server-only) | `Screens/Rewards.luau` code box | `Redeemed` (`Code_<CODE>` keys), `RedeemCode` packet | `ui/Rewards.model.json` |
| Community rewards | `CommunityService` (group reward, `FriendsInServer` attribute) | `Screens/Rewards.luau` rows (group, invite, favorite), coin bonus in `Coin.luau` via `Utils/CoinReward.luau` | `Redeemed.Social_Group`, `GameConfig.Community`, `ClaimGroupReward` packet | `ui/Rewards.model.json` |
| Animated models (code motion) | `Components/Rig.luau`, `Components/Openable.luau` in `ComponentService` | `Components/Motion.luau` in `ComponentController` | `Utils/Rig.luau`, `Utils/Motion.luau` (shared pure), part attributes `OpenAngle`/`Wave`/`Axis` | `world/Chest.model.json` |
| Global leaderboard | `Services/LeaderboardService/` (`Ranking.luau` pure, OrderedDataStore) | `Components/Leaderboard.luau` (tag `Leaderboard`, `View all` prompt), `Screens/Leaderboard.luau` (kit Shell top list, own rank first) | `GameConfig.Leaderboard`, ReplicatedStorage attribute `Leaderboard` (JSON), player attribute `LeaderboardRank`; [features/leaderboard-and-notifications.md](features/leaderboard-and-notifications.md) | `world/Leaderboard.model.json`, `ui/Leaderboard.model.json` (empty ScreenGui) |
| Badges | `AchievementService:Award(player, name)` (Welcome, FirstPurchase from ShopService, Streak7 from DailyRewardService) | none | `Config/Badges.luau` (ids, 0 = inert) | none |
| Starter quests (onboarding) | `TutorialService:Reached(player, milestone)` pays each quest once (Coin, DailyRewardService, `ShopOpened`, ShopService, InventoryService) | `Screens/Tutorial.luau` (checklist top-left, arrow to the quest's Hud button, beam to the nearest coin; chat moved bottom-left in `AppController`) | `Tutorial` (completed id set), `Config/Tutorial.luau` (text, reward, icon, target), `Utils/TutorialSteps.luau` (shared pure) | `ui/Tutorial.model.json` |
| Regional policy | `ComplianceService` (`PaidRandomItemsRestricted`, `PolicyLoaded` attributes) | Shop hides `Random` items | `ShopCatalog` `Random` | none |
| Translation | `Utils/Locale.luau` (`Format(player?, key, args, fallback)`) | static GUI text auto-translates; `Locale.Prepare` in `AppController` | none | `localization/Strings.csv` |
| Playtime gifts | `PlaytimeService` (`SessionStart`, `GiftsClaimed` attributes) | Hud `GiftButton` countdown | `GameConfig.PlaytimeGifts`, `Utils/PlaytimeGifts.luau` (shared pure), `ClaimPlaytimeGift` | `ui/Hud.model.json` |
| Premium bonus | coin payout in `Coin.luau` via `CoinReward.Bonus` | Rewards `PremiumRow` (Premium prompt) | `GameConfig.PremiumBonus` | `ui/Rewards.model.json` |
| Live moderation | `Services/AdminService/` (`Moderation.luau` pure), admins in `src/server/Config/Admins.luau` | chat `/kick`, `/ban`, `/unban`, `/announce` | none | none |
| Error reporting | `Services/ErrorReportService/` (`Errors.luau` pure), `TelemetryService:Error` | `AppController` forwards client errors | `ReportError` packet | none |
| Soft shutdown | `ShutdownService` (BindToClose, reserved holding server) | none | none | none |
| Display settings | `SettingsService` (0/1 toggles) | `SettingsController` (LowGraphics, ReduceMotion via `UI.Motion.SetReduced` and `Effects.Reduced`), Settings `Graphics` and `Motion` rows | `Settings.LowGraphics`, `Settings.ReduceMotion` | `ui/Settings.model.json` |
| Screen fitting | none | `UIController/DeviceScale.luau` resizes every `DeviceScale` UIScale | none | `DesignWidth`/`DesignHeight` attributes from `build_ui.py` |
| Studio test commands | `Services/DebugService/` | chat | none | none |
| Analytics | `TelemetryService` (session start/end with departure point, screens, stages, onboarding funnel, Shop funnel, purchases, daily claims, quests, coin economy, custom events; [features/analytics.md](features/analytics.md)) | `UIController:Open` sends `ScreenOpened`; Shop sends `ShopOpened` | `ScreenOpened`, `ShopOpened` packets, `SCREENS` allowlist | none |
| Platformer (genre module, optional) | `Services/PlatformerService/` (stages, checkpoints, death, respawn; Greybox from level data), calls `TelemetryService:StageReached` | `Controllers/PlatformerController.luau` (current pad outline) | `src/shared/Platformer/` (Config, Stages and Reach pure, `Levels/Sample.luau`), `PlatformerStage` attribute; [features/platformer.md](features/platformer.md) | Greybox built in code; `tools/platformer/` Plans |

**Dependencies between examples.** Delete in this order, or fix the listed references first:

| Removing | Also edit |
| --- | --- |
| Robux offers | Delete `GamePassService` and `Config/Monetization.luau`. Keep `PurchaseService/Products.luau` but empty its loop (PurchaseService requires it). Edit `Coin.luau` (DoubleCoins multiplier), `DebugService` (`/pass`), the Shop `ProductsSection`/`PassesSection` (`Shop.luau` requires `Monetization`), the `PromptOffer` packet with its `ShopService` handler and `Offers.luau`, and the `GamePassService` entry in `ComponentService`/`DebugService` Dependencies |
| Shop | `DebugService` (`/unlock`), Hud `ShopButton`, `Inventory` in `PlayerData` if unused, and the `Purchasing` require and asserts in `tests/run.luau` |
| Daily quests | `QuestService` and its registry line, `Screens/Quests.luau` and its `UIController` line, `Config/Quests.luau`, `Utils/DailyQuests.luau`, `ClaimQuest`, `Quests` in `PlayerData` (old saves keep it harmlessly), the `QuestsButton` row in `Screens/DailyReward.luau`, `Quests` in the `TelemetryService` `SCREENS` allowlist and its `QuestCompleted`/`QuestClaimed` calls, `ui/Quests.model.json` (`build_ui.py`), the `tests/quests*.luau` suites and their lines in `tests/run.luau`, `tests/e2e/quests.luau` and its `qa/affected.json` entry |
| Daily reward | `DebugService` (`/daily`, `/reset`), Hud `DailyButton`, `Daily` in `PlayerData` if unused, the `Daily` quest kind in `QuestService`, and the `DailyReward` require and asserts in `tests/run.luau` |
| Settings and sound | Hud `SettingsButton`; every `SoundController:PlaySfx` call (Hud, Shop, Settings, DailyReward) and the `SoundController` dependency of `UIController`; `Settings`/`CleanSetting` in `PlayerData` and their asserts in `tests/run.luau` |
| Notifications | `NotificationService` users (`DailyRewardService`, `QuestService`, `DebugService`, `AdminService`, `PlaytimeService`, `TutorialService`) and every `context.Notify` call; `UI.Toasts` stays in the kit |
| Studio test commands | Nothing else: `Utils/ChatCommands.luau` stays for AdminService |
| Pets | Delete `src/shared/Pets/`, `Services/PetService/`, `Controllers/PetController.luau` and both registry lines, `EquipPet`, `Pets` in `PlayerData` (old saves keep it harmlessly), the Pets section of `Screens/Inventory.luau`, `/pet` and the `Reset` call in `DebugService` (and `PetService` in its Dependencies), `tests/pets.luau`, `tests/pets-service.luau` and their lines in `tests/run.luau`, `tests/e2e/pet-follow.luau` and its `qa/affected.json` entry ([features/pets.md](features/pets.md)) |
| Inventory | Remove Pets first. Hud `InventoryButton`, `Equipped` in `PlayerData`, `Equip` packet, `Equipping` asserts in `tests/run.luau`; `/reset` in `DebugService` |
| Promo codes and community rewards | Hud `RewardsButton`, `Redeemed` in `PlayerData`, `RedeemCode`/`ClaimGroupReward` packets, `CommunityService` in `ComponentService` Dependencies and the friend bonus in `Coin.luau`, `Redeeming`/`CoinReward` asserts in `tests/run.luau` |
| Animated models | `world/Chest.model.json`; keep `Utils/Rig`, `Utils/Motion` and the components if anything else is tagged `Rig`; else remove them from `ComponentService`/`ComponentController` and the `Motion` asserts in `tests/run.luau` |
| Global leaderboard | `world/Leaderboard.model.json`, `Components/Leaderboard.luau` in `ComponentController`, `Screens/Leaderboard.luau` and its `UIController` line, `ui/Leaderboard.model.json` (`build_ui.py`), `Leaderboard` in the `TelemetryService` `SCREENS` allowlist, `GameConfig.Leaderboard`, `tests/leaderboard.luau`, `tests/e2e/leaderboard.luau` |
| Badges | `AchievementService` calls and Dependencies in `ShopService` and `DailyRewardService` |
| Starter quests | `TutorialService` calls and Dependencies in `Coin.luau` (`ComponentService`), `ShopService`, `DailyRewardService` and `InventoryService`, `Tutorial` in `PlayerData`, `TutorialSteps` asserts, the chat alignment line in `AppController` |
| Regional policy | `ComplianceService` in `ShopService` Dependencies, the `Random` checks in `ShopService` and `Shop.luau` |
| Playtime gifts | Hud `GiftButton` and its block in `Hud.luau`, `ClaimPlaytimeGift`, `PlaytimeGifts` asserts |
| Premium bonus | `CoinReward.Bonus` premium argument in `Coin.luau`, Rewards `PremiumRow` |
| Live moderation, error reporting, soft shutdown | Nothing else; each is self-contained (remove the service, its config and its registry line; `ReportError` and its `AppController` block for errors) |
| Analytics | Every `services.TelemetryService` call (Coin, ShopService, DailyRewardService, QuestService, GamePassService, PurchaseService, PlaytimeService, TutorialService, CodesService, CommunityService, ErrorReportService, PlatformerService) and its Dependencies entries, the `ShopOpened` packet and its call in `Shop.luau`, the `ScreenOpened` packet and its call in `UIController/init.luau`, `tests/telemetry.luau`, `tests/e2e/analytics-session.luau` |
| Platformer | Nothing else: delete `src/shared/Platformer/`, `Services/PlatformerService/`, `Controllers/PlatformerController.luau`, `tools/platformer/`, the `tests/platformer*.luau` files and their lines in `tests/run.luau`, and the `level:prove`/`platformer:removable` scripts. `pnpm run platformer:removable` proves it |
| Coins | `Cash` stays: Shop, Daily reward, Leaderboard and Robux packs use it |

After deleting, run `pnpm run check`: a leftover reference fails the strict type check, the Lune tests or the boot-time dependency check. When removing a `PlayerData` field, never reject old saves that still contain it: `Validate` only checks known keys.

Rules these examples follow, and new features must too:

- The server decides every outcome. Coins come from `Touched` on the server, purchases from `ShopService`, the daily day from the server clock. Screens only display and request.
- Pure rules (`Purchasing`, `DailyReward`, `CleanSetting`, `ChatCommands`) have no services or instances and are tested in `tests/run.luau`.
- Give feedback with notifications instead of per-screen message labels.
- Prices the client shows are computed with the same shared pure module the server charges with (`DailyDeal`), so they cannot disagree except across a day boundary, where the server wins.
- UI styling rules learned in Studio: a `UIGradient` tints its parent's own text, so gradient buttons keep their text in a child `Label`; give overlays an explicit `ZIndex` below the panel; look elements up by path when names repeat inside templates; the 🪙 emoji does not render in Roblox fonts (use 💰).
- Robux: create the pass or product on the Creator Dashboard, paste its id in `Config/Monetization.luau`. An id of 0 keeps the offer inert and the shop says so. Developer products only change profile data (see Purchases). Game pass ownership is cached as the `Pass_<Name>` player attribute; read it with `GamePassService:Owns(player, name)`.
- Sounds: ids in `Config/Sounds.luau` stay empty until found and verified with the roblox-sfx skill. Call `SoundController:PlaySfx(name)`; empty ids are silent.
- The loading screen is the one UI built in code: ReplicatedFirst runs before StarterGui replicates. It hides when data is loaded, or after 20 seconds.
- Kit screens (docs/design-system.md) lay themselves out from the device fit and need no design size. The older illustrated windows (Rewards, Tutorial) have fixed design sizes in pixels. Each such panel carries a `DeviceScale` UIScale with `DesignWidth`/`DesignHeight` attributes and `UIController/DeviceScale.luau` fits it to the screen (0.5x on phones to 1.3x on big monitors); Hud pieces follow a 960x540 reference. Animate a fitted panel toward its `Fitted` attribute, never toward 1.
- Promo codes live in `src/server/Config/Codes.luau` so clients cannot read unreleased codes. One-time grants (codes, group reward, starter quests) are recorded in the same frame as the coins, with no yield in between. When a check must yield first (the group reward asks Roblox), re-read the data after the yield and check again before granting, as `CommunityService` does; never grant on a value read before a yield.
- Badges, game passes and the group id are inert at 0. Create them on the Creator Dashboard, paste the id, and the code path activates.
- Paid random rewards (loot boxes) are marked `Random = true` in `ShopCatalog`; the shop hides and the server refuses them unless `ComplianceService` says the player's region allows them.
- Static GUI text that matches a `Source` in `assets/localization/Strings.csv` is translated by Roblox automatically. Build dynamic text with `Locale.Format(player?, key, args, englishFallback)` and add the key to the CSV.

### Analytics

`TelemetryService` wraps Roblox `AnalyticsService`. Results appear in the Creator Dashboard (Analytics) for published experiences only; Roblox ignores events sent from Studio, so in Studio each event is printed as `[Analytics] ...` instead.

| Call | Dashboard view | Logged by the examples |
| --- | --- | --- |
| `:Onboarding(player, step)` | Funnels, onboarding | `Joined`, `FirstCoin`, `OpenedShop`, `FirstPurchase`, each once per player per server |
| `:ShopStep(player, step, itemId?)` | Funnels, `Shop` | `Opened` (new session per opening), `Purchased` with the item |
| `:Economy(player, "Source"/"Sink", amount, transactionType, sku)` | Economy, currency `Coins` | coin pickup (Gameplay), daily reward and daily quest (TimedReward), shop purchase (Shop), coin pack (IAP) |
| `:Purchase(player, kind, sku, price)` | Custom events | `Purchase` once per granted purchase: value = price, fields kind (`Item`, `Product`, `GamePass`), sku, currency (`Coins` or `Robux`) |
| `:DailyClaimed(player, streak)` | Custom events | `DailyClaimed` with the streak day |
| `:QuestCompleted(player, id)` / `:QuestClaimed(player, id)` | Custom events | `QuestCompleted` / `QuestClaimed`, field 01 = the `Config/Quests` id |
| `:Custom(player, name, value?)` | Custom events | a game's own events |
| `SessionStart` / `SessionEnd` (automatic on join and leave, and on shutdown) | Custom events | duration in seconds; fields: last screen, last stage, last onboarding step (departure point) |
| `:ScreenOpened(player, screen)` | Custom events | every screen `UIController` opens, via the `ScreenOpened` packet; names outside `SCREENS` are dropped |
| `:StageReached(player, level, name?)` | Progression, `Stage` | each new platformer stage (`PlatformerService:Checkpoint`) |

Event list, departure point and tests: [features/analytics.md](features/analytics.md). Optional modules call TelemetryService, never the reverse, so they stay removable. Log every change of the currency through `:Economy`, or the economy charts drift from reality. Steps are fixed lists at the top of `TelemetryService.luau`; append new steps at the end, never renumber. Calls are server-only, never yield and never throw. Do not send personal data in custom fields.

### Studio test commands

`DebugService` creates chat commands only when `RunService:IsStudio()` is true; live servers never have them. Type them in the Studio chat during Play (agents use `user_keyboard_input`). Each answers with a notification.

| Command | Effect |
| --- | --- |
| `/cash <n>` | Add (or remove, if negative) coins |
| `/reset` | Reset coins, inventory, equipped item, redeemed codes, daily streak, starter quests and pets (the starter pet comes back on the next join) |
| `/pet <id>` | Collect one pet of `Pets/Config` through `PetService:Grant` |
| `/unlock` | Own every shop item |
| `/daily` | Make the daily reward claimable again, continuing the streak |
| `/pass <Name>` | Toggle a game pass from `Monetization.GamePasses`, for this session only |
| `/notify <text>` | Show a notification |

Add a command by adding a handler in `DebugService/init.luau`. Keep them Studio-only; never add a command path that a live client can reach.

## Systems

A system is a service (server) or controller (client): a ModuleScript table run by `src/shared/Lifecycle.luau`.

- **Services** own state, validation and game rules. Never trust the client: validate every request on the server.
- **Controllers** own input, camera, UI and presentation. They request changes from services; they never decide outcomes.

### When to make a new system

Make a new service when a feature has all of:

- its own state that other code should change only through its methods (a shop's stock, a round's timer, a player's inventory),
- its own lifetime: connections, per-player setup and cleanup, or timers,
- its own requests from clients.

On the client, all UI belongs to one `UIController`, with one child module per screen (see UI below). Make a separate controller only for non-UI client behaviour with its own state and per-frame work: `CameraController`, `VehicleController`, `PlacementController`. Screens reach those controllers through the registry.

Do not make a system for:

- part of an existing feature: add a child module to that system instead (see below),
- behaviour attached to tagged instances: use a component,
- constants: use `src/shared/Config`,
- stateless helpers: use a plain module next to the code that uses it, or in `src/shared/Utils` if several systems need it.

If a system's methods start being about two unrelated things, or other systems keep reaching into its data, split it into two systems.

### Structuring a system across files

Keep each system's concerns in separate files. Once a system has more than one concern (or its file passes about 300 lines), turn it into a folder. Rojo maps a folder containing `init.luau` to a single ModuleScript with the other files as its children, so the registry `require` does not change.

```text
src/server/Services/ShopService/
	init.luau
	Catalog.luau
	Purchasing.luau
	Types.luau
src/client/Controllers/CameraController/
	init.luau
	Modes.luau
	Smoothing.luau
```

| File | Role |
| --- | --- |
| `init.luau` | The only file with `Name`, `Dependencies`, `Init`, `Start` and `Destroy`, and the only one in `Registry.luau`. Owns the system's state, connections and packet handlers, and routes each request to a child module. |
| Child modules (`Catalog`, `Purchasing`, `Modes`, ...) | One concern each. Plain modules: no lifecycle, no connections or state at module level, never registered. They receive what they need (the registry, the player, state) as arguments. |
| `Types.luau` | Types shared between the system's files. |

- Only `init.luau` wires children together. Children may require `Types` and pure siblings such as `Catalog`, but never `init.luau` and never in a cycle.
- Split by responsibility, not by line count: data lookup, validation and mutation, networking, and presentation belong in different files.
- Non-UI controllers follow the same pattern, for example `CameraController/init.luau` with `Modes.luau` and `Smoothing.luau`.

```lua
--!strict

local Catalog = require(script.Parent.Catalog)
local Types = require(script.Parent.Types)

local Purchasing = {}

function Purchasing.Buy(context: Types.Context, player: Player, itemId: string): boolean
	local item = Catalog.Get(itemId)
	if not item then
		return false
	end
	return context.Services.DataService:AdjustCash(player, -item.Price)
end

return Purchasing
```

```lua
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Packets)
local Purchasing = require(script.Purchasing)
local Types = require(script.Types)

local ShopService = { Name = "ShopService", Dependencies = { "DataService" } }
local context: Types.Context = { Services = {} }

function ShopService.Init(_self: any, registry: { [string]: any })
	context.Services = registry
end

function ShopService.Start(_self: any)
	Packets.Buy.OnServerInvoke = function(player: Player, itemId: string)
		return Purchasing.Buy(context, player, itemId)
	end
end

function ShopService.Destroy(_self: any)
	Packets.Buy.OnServerInvoke = nil
end

return ShopService
```

### UI

`UIController` (`src/client/Controllers/UIController`) owns every screen. It ships with the example screens listed under Example features. Screens find elements with `UIController/Find.luau`.

Author ScreenGuis as local `.model.json` or `.rbxmx` files under `assets/ui`, synced into StarterGui. UIController owns behavior. Use MCP for inspection and screenshots; export any Studio-authored GUI back to disk before calling it complete.

```text
src/client/Controllers/UIController/
	init.luau
	Types.luau
	Screens/
		<Name>.luau
```

- **Adding a screen:**
  1. Create a local ScreenGui model in assets/ui named after the screen.
  2. Add `Screens/<Name>.luau` using the template below.
  3. Add `<Name> = require(script.Screens.<Name>)` to the `modules` table in `init.luau`.
- **What `init.luau` does:**
  - Waits up to 15 seconds for each ScreenGui with `WaitFor`. If one is missing, it warns with the expected path and disables only that screen.
  - Sets `ResetOnSpawn = false` so screens survive respawns.
  - Creates each screen, tracks which are open, closes other modals when a modal opens, and destroys everything in `Destroy`.
- **API for other systems:** `UIController:Open(name)`, `UIController:Close(name)` and `UIController:IsOpen(name)`.
- **Screen contract** (`Types.luau`):
  - A screen module returns `{ new = function(context, gui): Screen }`.
  - The screen object has `Modal`, `StartsOpen`, `Open`, `Close` and `Destroy`.
  - Non-modal screens (HUD, notifications) can be open together. Opening a modal screen (shop, settings) closes other modals.
  - Screens may hold state because they are created objects. They own their connections through a Trove and clean them up in `Destroy`.
- **What screens receive:** `context.Controllers` (the controller registry), `context.Open`, `context.Close` and `context.Notify(text)`. Screens never require each other; open another screen through `context.Open`.
- **What screens may do:** send requests through `Packets` and display player data through `context.Controllers.DataController` (see Player data). They never decide outcomes.
- **Finding elements:** look up authored elements by name inside `gui` and check their class (`IsA`) before use, so a renamed element fails visibly rather than erroring.
- **Complex client logic** such as a placement preview goes in its own controller, which the screen calls through `context.Controllers`.

```lua
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Types = require(script.Parent.Parent.Types)

local Hud = {}

function Hud.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()

	trove:Add(context.Controllers.DataController:Observe({ "Cash" }, function(cash: any)
		local label = gui:FindFirstChild("Cash", true)
		if label and label:IsA("TextLabel") then
			label.Text = if type(cash) == "number" then string.format("%d", cash) else "..."
		end
	end))

	return {
		Modal = false,
		StartsOpen = true,
		Open = function(_self: Types.Screen)
			gui.Enabled = true
		end,
		Close = function(_self: Types.Screen)
			gui.Enabled = false
		end,
		Destroy = function(_self: Types.Screen)
			trove:Destroy()
		end,
	}
end

return Hud
```

### Adding a system

1. Create `src/server/Services/NameService.luau` or `src/client/Controllers/NameController.luau`.
2. Return a table with a unique `Name` matching the file name, `Dependencies` (names of the systems it calls, `{}` if none) and all three hooks `Init`, `Start` and `Destroy` (empty when unused). `Lifecycle.new` refuses to boot otherwise, naming the system, and the registry type check fails.
3. Add a `require` to that side's `Registry.luau`, after every system it depends on.

```lua
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Packets)

local ExampleService = { Name = "ExampleService", Dependencies = { "DataService" } }
local services: { [string]: any } = {}

function ExampleService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function ExampleService.Start(_self: any)
	Packets.GetCash.OnServerInvoke = function(player: Player)
		local data = services.DataService:GetData(player)
		return if data then data.Cash else 0
	end
end

function ExampleService.Destroy(_self: any)
	Packets.GetCash.OnServerInvoke = nil
end

return ExampleService
```

The matching packet in `Packets.luau` would be `GetCash = Packet("GetCash"):Response(Packet.NumberF64):RateLimit(5, 1)`, and a controller calls it with `local cash = Packets.GetCash:Fire()`.

### Lifecycle rules

- Every system declares `Dependencies`, `Init`, `Start` and `Destroy`. `Lifecycle.new` asserts it at boot and checks that every dependency is registered earlier, so a wrong registry order fails immediately with the system's name (tested in `tests/lifecycle.luau`).
- Order: every system's `Init` runs in registry order, then every `Start` in registry order. Startup happens once per session; there is no hot reload.
- `Init(self, registry)` receives the complete name-to-system table. Store it and set up local state only. Do not call other systems here: they may not be initialised yet.
- `Start(self)` connects events, binds packets and begins work. Other systems are safe to call from here on.
- Hooks must return promptly. Never yield or run permanent loops inside them; use `task.spawn` or connections instead.
- `Destroy(self)` disconnects connections, destroys instances and cancels owned threads. It must tolerate a partially completed `Init` and being called when `Start` never ran.
- Module loading must have no side effects: no connections, instances or yields at require time.
- Errors in `Init`/`Start` are reported as `[System.Phase]`; the lifecycle then destroys initialised systems in reverse order and stops startup. Duplicate names and repeated starts are rejected.
- The server calls `Destroy` through `BindToClose`; the client bootstrap does so when destroyed. Both bootstraps set a `Ready` attribute once startup succeeds.

### Using other systems

- Access other systems through the registry captured in `Init` (`services.DataService:GetData(player)`), not by requiring their modules directly. Direct requires break when the registry order changes and hide dependencies.
- Dependencies must point one way. If two systems need each other, give one a `Signal` (`ReplicatedStorage.Packages.Signal`) that the other connects to in `Start`, as `DataService.PlayerLoaded` does.
- Clean up with Trove (`ReplicatedStorage.Packages.Trove`), as `AppController` does, or with plain connection lists.
- Add only long-lived objects to a Trove. A thread or instance created per event (a respawn timer, a toast) must not be `trove:Add`ed, or the Trove grows for the whole server lifetime: keep it in a field or set, remove it when it finishes and cancel what is left in `Destroy`/`Stop`, as `Coin` and `Notifications` do.

### Components

Use a component for behaviour attached to many tagged instances (doors, pickups, hazards, spinners). Use a system for game-wide state. Components use the Component package and CollectionService tags.

- Put client components in `src/client/Components` and server components in `src/server/Components`. Add the module's `require` to the `factories` list in `ComponentController` or `ComponentService`.
- A component module returns a factory `function(registry)` that creates and returns the class. The loader calls it in `Start`, so requiring the module has no side effects, and the component can reach systems through the registry.
- Cast the class to `any` and type `self` explicitly, because the package's inferred types do not work in strict mode. Examples: `src/client/Components/Spinner.luau` (presentation: tag a part `Spinner`, optional `SpinSpeed` attribute in degrees per second) and `src/server/Components/Coin.luau` (authoritative reward with Trove cleanup).
- Use `Construct` for setup, `Start` for connections, `Stop` for cleanup, and `HeartbeatUpdate`/`RenderSteppedUpdate` for per-frame work. Components start only under `workspace` and `Players` unless `Ancestors` is given.
- Server components own authoritative behaviour; client components are presentation only. Destroying the class stops tag tracking but does not stop already running instances, so it is suitable only at shutdown.

```lua
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Component = require(ReplicatedStorage.Packages.Component)

type Door = { Instance: Instance }

return function(services: { [string]: any })
	local Door = Component.new({ Tag = "Door" }) :: any

	function Door.Start(self: Door) end

	function Door.Stop(self: Door) end

	return Door
end
```

### Packages

Shared packages are in `ReplicatedStorage.Packages`; server-only ones in `ServerScriptService.ServerPackages`. Add new ones to `wally.toml` and run `pnpm run setup`. Commit `wally.toml` and `wally.lock`.

| Package | Use it for |
| --- | --- |
| `Trove` | Cleaning up connections, instances and threads owned by a system or component. |
| `Signal` | Custom events between systems. Also used by Packet for `OnServerEvent`/`OnClientEvent`. Prefer `Fire`; Packet uses `FireDeferred`. |
| `Component` | Tag-driven behaviour; see Components. |
| `Input` | Client input: `Input.Keyboard.new()`, `Input.Mouse.new()`, `Input.Gamepad.new()`, `Input.Touch.new()`, and `Input.PreferredInput.observe(callback)` to adapt UI to the current device. Create them in a controller's `Start` and `Destroy` them in `Destroy`. |
| `WaitFor` | Waiting for authored instances with a timeout, such as `WaitFor.Child(parent, "Name", 15)`. It returns a Promise: use `:andThen`/`:catch`, and on failure `warn` with the full path and leave that feature disabled rather than hanging. |
| `TableUtil` | Table helpers (`Copy`, `Sync`, `Reconcile`, `Map`, `Filter`, `Keys`, `Values`, ...). Use it instead of rewriting common helpers. |
| `ProfileStore` | Server only, used by `DataService` alone. |
| `Replica` | Replicating player data to clients, used by `DataService` and `DataController`; see Player data. |

Promise, Symbol and Signal also arrive as dependencies of Component and WaitFor. Do not add packages that duplicate these, Packet or Replica (no Comm, Net, TypedRemote, ReplicaService, Janitor or Knit) without the user's agreement.

Replica ([MadStudioRoblox/Replica](https://github.com/MadStudioRoblox/Replica)) is not on Wally, so it is vendored unmodified in `vendor/Replica` at commit `9cae236`, with its Apache-2.0 `LICENSE`. It requires itself from fixed paths, so `default.project.json` maps it to `ReplicatedStorage.ReplicaClient`, `ReplicatedStorage.ReplicaShared` and `ServerScriptService.ReplicaServer`; do not move it. `vendor/.luaurc` turns off type checking for it. To update, replace `src/`, `LICENSE` and `README.md` with a newer upstream commit, update the commit above, and run `pnpm run check` and a Play test. Do not use Wally forks of Replica without checking them.

### Networking

- Define every Packet channel in `src/shared/Packets.luau`. The server errors if a packet is defined after the first frame.
- `Packet(name, ...types)` declares an event; `:Response(...types)` makes it a request with a 10-second default timeout. Raise `ResponseTimeout` for anything that waits on a save.
- Services bind `OnServerEvent`/`OnServerInvoke` in `Start` and clear them in `Destroy`. Validate the sender, every argument and range on the server.
- Rate limit every packet the client can send by chaining `:RateLimit(count, window)`, allowing `count` calls per `window` seconds per player: `Buy = Packet("Buy", Packet.String):Response(Packet.Boolean8):RateLimit(5, 1)`. The server drops excess calls before they reach handlers (warning in Studio). A dropped request gets no reply, so the client's `Fire` returns `ResponseTimeoutValue` after `ResponseTimeout`; debounce buttons on the client so normal use never hits the limit.
- For limits that are not per packet (per action, per target, shared across packets), use `Utils/RateLimit` directly: `local limiter = RateLimit.new(3, 10)`, then `limiter:Allow(player)`. Call `limiter:Remove(player)` when the player leaves.
- Packet is for actions and Replica is for state. Clients send requests and receive events through Packet; the server's player data reaches clients through Replica (see Player data). Do not add packets that mirror data a replica already holds.
- Prefer Packet over RemoteEvents and RemoteFunctions. Use attributes only for simple values that belong to an instance, such as a plot's owner or the Bootstraps' `Ready`.

### Player data

- Only `DataService` touches ProfileStore. Other services call `GetData`, `Set`, `AdjustCash`, `RequestSave` and `WaitForSave`.
- Saving is automatic: ProfileStore autosaves every session periodically and on release. Do not call `RequestSave` after ordinary changes (cash, inventory, progress); DataStore budgets are per key and frequent forced saves get throttled. `RequestSave` is for rare moments that must hit disk soon (end of a round, a trade), and `WaitForSave` is reserved for purchases.
- Each loaded player gets a `PlayerData` replica that replicates to that player only. Its `Data` is `PlayerData.PublicView(data)`: a separate table holding every non-private key, whose nested tables are shared with the profile. The replica is internal to `DataService`; never write to it from elsewhere, because a top-level change made on it would not be saved.
- Change player data only with `DataService:Set(player, path, value)` or `DataService:AdjustCash(player, amount)`. They update the profile (saved) and the replica (sent to the client) together. Assigning to the data table from `GetData` saves but never reaches the client. Two exceptions write the data table directly: private keys (below) and final writes in `PlayerReleasing`, where the player is leaving and nothing needs to reach the client.
- Private keys are listed in `PlayerData.Private` (`SchemaVersion`, `LastSeenAt`, `Receipts`). They are saved but never replicated: the replica holds `PlayerData.PublicView(data)`. `Set` refuses them; server code writes them directly on the data table. Put any new server-only field there.
- Arrays: set the whole (small) table with `Set`. If a game needs large replicated lists, add a `DataService` method wrapping the replica's `TableInsert`/`TableRemove` that also updates the profile, rather than exposing the replica.
- Replicated data cannot contain arrays with gaps or keys that are not strings or numbers.
- The whole data table is sent once when the player loads; after that each change sends only its path and value to the owner. `DataService:Set` skips unchanged non-table values. Keep traffic small: change the deepest path that changed rather than setting a whole table, and never change player data every frame (per-frame values belong in Packet events or client-side state).
- On the client, read data through `DataController`: `Get(path?)` returns the current value (nil until loaded), `Observe(path, callback)` calls `callback(value)` once the data loads and after every change at, above or below `path`, and returns a connection to add to a Trove. `Loaded` fires once with the data table and `IsLoaded()` checks it. Treat values from `Get` as read-only.
- Data that other players should see (leaderboards, public stats) needs its own replica with `:Replicate()`, or an attribute; never replicate another player's `PlayerData`.
- For per-player setup, connect to `DataService.PlayerLoaded(player, data)` in `Start`, not `Players.PlayerAdded` (which fires before data exists). Loading always yields, so every service that connects in `Start` sees every player, including those already in the server.
- To react on the server when a value changes (leaderstats, achievements), connect to `DataService.Changed(player, path, value)`. It fires for every `Set` and `AdjustCash`.
- For per-player cleanup, connect to `DataService.PlayerReleasing(player, data)`. It fires just before the session is saved and released, on leave and on shutdown. Write final state directly into `data` there (the one place outside private keys where that is allowed), without yielding. `DataService` is registered first, so it is destroyed last; do not disconnect `PlayerLoaded`/`PlayerReleasing` connections in your own `Destroy`, or the shutdown release will miss you.
- Check `GetData` for nil in every handler, and never keep the data table across a yield. On the client, show data through `DataController:Observe` so nothing is shown before it loads.
- When adding a field, update `Data`, `Template` and `Validate` in `src/server/Data/PlayerData.luau` together. Add an explicit migration before changing `SchemaVersion`. Never reset progress for invalid data.

### Purchases

`PurchaseService` owns `MarketplaceService.ProcessReceipt`. Nothing else may set it; Roblox allows only one handler.

- **Adding a developer product:** add `[productId] = function(player, services): boolean` to `src/server/Services/PurchaseService/Products.luau`. Return `true` once the reward is granted, `false` to have Roblox retry later.
- **Grants change only the player's profile data** (through `services.DataService`), such as `services.DataService:AdjustCash(player, 500)`. The receipt ID is recorded in the same profile (`Receipts`), and the purchase is confirmed only after one save contains both, so a crash cannot grant twice or lose a paid reward. Rewards outside the profile (server-wide effects) are not protected this way; ask the user before adding them.
- Grants must not yield, prompt or wait on the player: the receipt is recorded right after the grant returns, and a yield would let a save capture the reward without it. If the player has left or their data is not loaded, the purchase stays pending and Roblox retries it when they next join.
- Prompt purchases from the client with `MarketplaceService:PromptProductPurchase(player, productId)`; never grant from a client request.
- Game passes are not receipts: check ownership with `MarketplaceService:UserOwnsGamePassAsync` on the server (and on `PromptGamePassPurchaseFinished`), not in `Products`.
- Receipt IDs are retained for deduplication. Monitor profile size before adding high-volume purchases; do not prune receipts without a durable replacement ledger.
