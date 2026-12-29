## Layout

| Files | Studio destination | Contents |
| --- | --- | --- |
| `src/server` | `ServerScriptService` | `Bootstrap.server.luau`, `Registry.luau`, `Features/`, and the core's `Services/`, `Data/`, `Components/` |
| `src/client` | `StarterPlayer.StarterPlayerScripts` | `Bootstrap.client.luau`, `Registry.luau`, `Features/`, `UI/` (the kit), and the core's `Controllers/`, `Components/` |
| `src/shared` | `ReplicatedStorage` | `Features/`, and the core's `Lifecycle`, `FeatureLoader`, `Packet/`, `Packets`, `Config/`, `Utils/` |
| `Packages` | `ReplicatedStorage.Packages` | Generated Wally dependencies |
| `ServerPackages` | `ServerScriptService.ServerPackages` | Generated server-only Wally dependencies |
| `vendor/Replica` | `ReplicatedStorage.ReplicaClient`, `ReplicatedStorage.ReplicaShared`, `ServerScriptService.ReplicaServer` | Vendored Replica (see Packages) |

- Edit code on disk; Rojo syncs it. Code lives directly in the service roots, with no Client/Server/Shared wrapper folders.
- Rojo owns mapped folders. Unknown children at service roots are preserved. Workspace content, UI and lighting are authored on disk where supported; see docs/assets.md for ownership and export rules.
- Tag authoring-only content in Workspace (prefab libraries, reference models, anything the game reads from a copy elsewhere) `EditorOnly`. `Bootstrap.server.luau` moves tagged instances into `ServerStorage.EditorOnly` before any system starts, so they stay editable in Studio but are never replicated to players. Never tag something code reads from Workspace.
- Server-only code (secrets, rules, data) belongs in `src/server`. Everything in `src/shared` is visible to clients.
- Put a feature's tunable constants in its `Config.luau` as frozen tables (the core's are in `src/shared/Config`), or in a server module if clients must not see them.
- Put pure logic in plain modules (such as `src/server/Data`) with no service dependencies.
- Keep `src/shared` tidy: its root holds only the framework (`Lifecycle`, `FeatureLoader`, `Packet`, `Packets`) and folders. Reusable, game-agnostic helpers used by more than one system go in `src/shared/Utils` (such as `Utils/RateLimit`), one module per helper. Server-only helpers go in `src/server/Utils`. Helpers used by a single feature stay in that feature's folders.

## Features

The core is what every game keeps: data, networking, lifecycle, the UI kit and `UIController`, the coin counter and coins, notifications, analytics, sound, loading, Studio commands. Everything else is a feature: the `Features/<Name>` folders on each side, holding all it owns. `FeatureLoader` finds them by module name, so **adding or deleting a feature edits no list**.

| File | Role |
| --- | --- |
| `src/shared/Features/<Name>/Config.luau` | Frozen settings (other pure shared data and rules sit beside it: `Rules.luau`, `Catalog.luau`) |
| `src/shared/Features/<Name>/Packets.luau` | Its packets; the feature's service requires it, so they are defined at boot |
| `src/server/Features/<Name>/<X>Service.luau` (or a folder) | A system, started by `Lifecycle` in dependency order |
| `src/server/Features/<Name>/Data.luau` | Its saved fields: `{ Template, Validate }`, added to `PlayerData` |
| `src/server/Features/<Name>/Commands.luau` | Its Studio chat commands and what `/reset` clears |
| `src/client/Features/<Name>/Page.luau` | Its part of a menu ([Menus](#menus)) |
| `src/client/Features/<Name>/Screen.luau` | An always-visible layer that is not a menu (the tutorial) |
| `src/client/Features/<Name>/<X>Controller.luau` | A client system (only for non-UI behaviour with its own state) |
| `src/{server,client}/Features/<Name>/Components/*` | Tagged-instance behaviour |
| `tests/Features/<Name>/*.luau`, `tests/e2e/<Name>/*.luau` | Its headless tests and Studio scenarios, found by folder too |

**Add a feature.** Copy the nearest one ([features.md](features.md) lists them): `Daily` for a claim with saved state and a menu tab, `Codes` for a request with a text field, `Pets` for things in the world, `Settings` for a page over core data. Create only the files it needs, add its entry to `tools/features/features.json`, then `pnpm run check`.

**Remove a feature.** `pnpm run feature:remove <Name>... --dry-run`, then without `--dry-run`, then `pnpm run check`. Features that `requires` it go with it. `pnpm run feature:removable --all` proves every removal, alone and all at once, in temporary copies.

**The rules that keep this true** (`tools/features/features.test.mjs`, in `check`):

- The core never names a feature. A core system or another feature that uses one only when it is there lists its system in `Optional` instead of `Dependencies` and guards every call: `local pets = services.PetService if pets then ... end`.
- A feature that cannot work without another (it requires its modules or depends on its system) lists it in `requires`.
- Removing saved fields never rejects old saves: `Validate` only checks the keys it knows.

Rules the shipped features follow, and new ones must too:

- The server decides every outcome. Coins come from `Touched` on the server, purchases from `ShopService`, the daily day from the server clock. Pages only display and request.
- Pure rules have no services or instances and are tested in `tests/Features/<Name>/`.
- What the client previews is computed with the same shared pure module the server decides with (`DailyDeal`, `Rules`), so they cannot disagree except across a day boundary, where the server wins.
- Give feedback with notifications, never with a message label of your own.
- One-time grants (codes, group reward, the tutorial reward) are recorded in the same frame as the coins, with no yield in between. When a check must yield first (the group reward asks Roblox), re-read the data after the yield and check again before granting, as `CommunityService` does.
- Anything players could exploit by reading it early stays in `src/server` (`Features/Codes/Codes.luau`).
- Robux passes, products, badges and the group id are inert at 0. Create them on the Creator Dashboard, paste the id, and the code path activates.
- Paid random rewards (loot boxes) are marked `Random = true` in the catalog; the shop hides and the server refuses them unless `ComplianceService` says the player's region allows them.
- Sounds: call `SoundController:PlaySfx(name)`; ids in `Config/Sounds.luau` stay empty (silent) until found and verified with the roblox-sfx skill.
- Static text that matches a `Source` in `assets/localization/Strings.csv` is translated by the UI kit (`Locale.Text`, then capitals); GUI text outside the kit, by Roblox automatically. Build dynamic text with `Locale.Format(player?, key, args, englishFallback)` and add the key to the CSV.

## Menus

A game never builds a menu. It lists its menus, features fill them with cards or rows, and the kit draws them.

| What | Where | Changes when |
| --- | --- | --- |
| Which menus exist: name, title, icon, HUD key, wallet | `src/shared/Config/Menus.luau` | the game wants another menu or another order |
| What is in a menu | `src/client/Features/<Name>/Page.luau` | a feature shows something |
| How everything looks | `src/client/UI/Theme.luau` (frozen: owner Ticket) | the game is reskinned |
| How menus open, close, badge, tab and refresh | `UIController` (`init`, `Menu`) | never per game |

A page is a function returning data. It creates no instance and connects nothing:

```lua
return function(context: Types.Context): Types.Page
	return {
		Name = "Codes",
		Menu = "Rewards", -- a Config/Menus Name
		Tab = "Codes", -- pages of one menu with the same Tab share it; tabs show from two up
		Icon = "Code", -- the tab's icon
		Order = 4,
		Rows = function(): { UI.RowProps }
			return {
				{
					Name = "Code",
					Icon = "Code",
					Title = "Promo code",
					Input = { Placeholder = "Enter a code" },
					Action = { Name = "Redeem", Text = "Redeem", OnClick = redeem },
				},
			}
		end,
	}
end
```

- `Cards` for things to pick from (a shop, a collection): the player selects one and the footer shows its `About`, `Note` and one `Action`. `Rows` for lines to read or set. A page has one or the other.
- A menu fills the screen height and never scrolls: the kit sizes what fits and puts the rest on the next page. `Size` says how small cards may get (`Small`: a large collection, `Whole`: a calendar on one page), `Dense` gives thin rows (a ranking), `Empty` is the line shown when there is nothing, `Status` what the footer says under rows (a countdown, a hint).
- A `Page.luau` may return a list of pages, for a feature with several tabs.
- `UIController` calls `Cards` or `Rows` again when player data, an attribute of the player or the second changes while the menu is open. They are matched by `Name` (unique in a tab), so a row keeps its instance and the text being typed.
- Optional: `Badge()` (true when there is news: a red dot on the HUD key and the tab), `AutoOpen()` (open by itself once the data is loaded), `Opened()` (the player looked at it).
- `context` gives the page `Data(path)`, `Request(fire, reply)` (one request at a time, with the error sound and toast handled), `Notify`, `Open(menu, tab?)`, `Close`, `Controllers`. `Types.luau` has every signature.
- A menu no page attaches to does not exist: no window, no HUD key.
- Other systems call `UIController:Open(name, tab?)`, `:Close(name)`, `:IsOpen(name)`, `:IsModalOpen()` and `:Notify(text)`.

**Add a menu:** one entry in `Config/Menus.luau`, one page naming it. **Reskin:** `Theme.luau` and the menus' `Icon`; no page changes. `tests/menus.luau` opens every menu and tab and taps every key without naming any; the `menus` scenario does the same on the four devices. The contract scan ([design-system.md](design-system.md#contract-scan)) fails `check` on a menu built any other way.

Something that is neither cards nor rows (a wheel) is a new kit component: see [design-system.md](design-system.md#add-a-component). An always-visible layer that is not a menu is a `Screen.luau` returning `function(context): { Refresh?, Destroy }`, drawn with kit components on `UI.Mount(name, layer)`.

### Analytics

`TelemetryService` wraps Roblox `AnalyticsService`. Results appear in the Creator Dashboard (Analytics) for published experiences only; Roblox ignores events sent from Studio, so in Studio each event is printed as `[Analytics] ...` instead.

| Call | Dashboard view | Logged by the examples |
| --- | --- | --- |
| `:Onboarding(player, step)` | Funnels, onboarding | `Joined`, `FirstCoin`, `OpenedShop`, `FirstPurchase`, each once per player per server |
| `:Funnel(player, funnel, step, stepName, item?)` | Funnels, `<funnel>` | the shop's: 1 `Opened` (a new session per opening), 2 `Purchased` with the item |
| `:Economy(player, "Source"/"Sink", amount, transactionType, sku)` | Economy, currency `Coins` | coin pickup (Gameplay), daily reward and daily quest (TimedReward), shop purchase (Shop), coin pack (IAP) |
| `:Purchase(player, kind, sku, price)` | Custom events | `Purchase` once per granted purchase: value = price, fields kind (`Item`, `Product`, `GamePass`), sku, currency (`Coins` or `Robux`) |
| `:Custom(player, name, value?, ...fields)` | Custom events | a feature's own: `DailyClaimed` (streak day), `QuestCompleted` and `QuestClaimed` (field 01 = quest id), `ScriptError` (side, key) |
| `SessionStart` / `SessionEnd` (automatic on join and leave, and on shutdown) | Custom events | duration in seconds; fields: last screen, last stage, last onboarding step (departure point) |
| `:ScreenOpened(player, screen)` | Custom events | every screen `UIController` opens, via the `ScreenOpened` packet; names outside `Hud` and `Config/Menus` are dropped |
| `:StageReached(player, level, name?)` | Progression, `Stage` | each new platformer stage (`PlatformerService:Checkpoint`) |

Event list, departure point and tests: [features/analytics.md](features/analytics.md). Features call TelemetryService, never the reverse, so they stay removable. Log every change of the currency through `:Economy`, or the economy charts drift from reality. Steps are fixed lists at the top of `TelemetryService.luau`; append new steps at the end, never renumber. Calls are server-only, never yield and never throw. Do not send personal data in custom fields.

### Studio test commands

`DebugService` creates chat commands only when `RunService:IsStudio()` is true; live servers never have them. Type them in the Studio chat during Play (agents use `user_keyboard_input`). Each answers with a notification.

| Command | Effect |
| --- | --- |
| `/cash <n>` | Add (or remove, if negative) coins |
| `/reset` | Reset coins and each kept feature's saved state (inventory, codes, daily streak, tutorial, pets; the starter pet comes back on the next join); the reply names what was reset |
| `/pet <id>` | Collect one pet through `PetService:Grant` |
| `/unlock` | Own every shop item |
| `/daily` | Make the daily reward claimable again, continuing the streak |
| `/pass <Name>` | Toggle a game pass from `Monetization.GamePasses`, for this session only |
| `/notify <text>` | Show a notification |

A feature adds its commands in its server `Commands.luau`: `{ Commands = { name = function(player, args, services): string }, Reset? }`. Keep them Studio-only; never add a command path that a live client can reach.

## Systems

A system is a service (server) or controller (client): a ModuleScript table run by `src/shared/Lifecycle.luau`.

- **Services** own state, validation and game rules. Never trust the client: validate every request on the server.
- **Controllers** own input, camera, UI and presentation. They request changes from services; they never decide outcomes.

### When to make a new system

Make a new service when a feature has all of:

- its own state that other code should change only through its methods (a shop's stock, a round's timer, a player's inventory),
- its own lifetime: connections, per-player setup and cleanup, or timers,
- its own requests from clients.

On the client, all UI belongs to one `UIController`, filled by feature pages ([Menus](#menus)). Make a separate controller only for non-UI client behaviour with its own state and per-frame work: `CameraController`, `VehicleController`, `PlacementController`. Pages reach those controllers through `context.Controllers`.

Do not make a system for:

- part of an existing feature: add a child module to that system instead (see below),
- behaviour attached to tagged instances: use a component,
- constants: use the feature's `Config.luau`,
- stateless helpers: use a plain module next to the code that uses it, or in `src/shared/Utils` if several systems need it.

If a system's methods start being about two unrelated things, or other systems keep reaching into its data, split it into two systems.

### Structuring a system across files

Keep each system's concerns in separate files. Once a system has more than one concern (or its file passes about 300 lines), turn it into a folder. Rojo maps a folder containing `init.luau` to a single ModuleScript with the other files as its children, so `FeatureLoader` finds it the same way.

```text
src/server/Features/Shop/ShopService/
	init.luau
	Catalog.luau
	Purchasing.luau
	Types.luau
src/client/Features/Camera/CameraController/
	init.luau
	Modes.luau
	Smoothing.luau
```

| File | Role |
| --- | --- |
| `init.luau` | The only file with `Name`, `Dependencies`, `Init`, `Start` and `Destroy`, and the only one `Lifecycle` starts. Owns the system's state, connections and packet handlers, and routes each request to a child module. |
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
local Packets = require(ReplicatedStorage.Features.Shop.Packets)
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

### Adding a system

1. Create `src/server/Features/<Feature>/NameService.luau` or `src/client/Features/<Feature>/NameController.luau`: the name's ending is what registers it.
2. Return a table with a unique `Name` matching the file name, `Dependencies` (names of the systems it calls, `{}` if none), optionally `Optional` (removable systems it uses only when registered, each call guarded) and all three hooks `Init`, `Start` and `Destroy` (empty when unused). `Lifecycle.new` refuses to boot otherwise, naming the system.

Only a core system (integrator) is listed in `Registry.luau`.

```lua
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Features.Example.Packets)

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

The matching packet in the feature's `Packets.luau` would be `GetCash = Packet("GetCash"):Response(Packet.NumberF64):RateLimit(5, 1)`, and a controller calls it with `local cash = Packets.GetCash:Fire()`.

### Lifecycle rules

- Every system declares `Dependencies`, `Init`, `Start` and `Destroy`. `Lifecycle.new` asserts it at boot, sorts the systems so that each comes after its dependencies (and its `Optional` systems when present), and fails with the system's name on a missing dependency or a cycle (tested in `tests/lifecycle.luau`).
- Order: every system's `Init` runs in dependency order, then every `Start` in the same order. Startup happens once per session; there is no hot reload.
- `Init(self, registry)` receives the complete name-to-system table. Store it and set up local state only. Do not call other systems here: they may not be initialised yet.
- `Start(self)` connects events, binds packets and begins work. Other systems are safe to call from here on.
- Hooks must return promptly. Never yield or run permanent loops inside them; use `task.spawn` or connections instead.
- `Destroy(self)` disconnects connections, destroys instances and cancels owned threads. It must tolerate a partially completed `Init` and being called when `Start` never ran.
- Module loading must have no side effects: no connections, instances or yields at require time.
- Errors in `Init`/`Start` are reported as `[System.Phase]`; the lifecycle then destroys initialised systems in reverse order and stops startup. Duplicate names and repeated starts are rejected.
- The server calls `Destroy` through `BindToClose`; the client bootstrap does so when destroyed. Both bootstraps set a `Ready` attribute once startup succeeds.

### Using other systems

- Access other systems through the registry captured in `Init` (`services.DataService:GetData(player)`), not by requiring their modules directly. Direct requires hide dependencies.
- Dependencies must point one way. If two systems need each other, give one a `Signal` (`ReplicatedStorage.Packages.Signal`) that the other connects to in `Start`, as `DataService.PlayerLoaded` does.
- Clean up with Trove (`ReplicatedStorage.Packages.Trove`), as `AppController` does, or with plain connection lists.
- Add only long-lived objects to a Trove. A thread or instance created per event (a respawn timer, a toast) must not be `trove:Add`ed, or the Trove grows for the whole server lifetime: keep it in a field or set, remove it when it finishes and cancel what is left in `Destroy`/`Stop`, as `Coin` and `Notifications` do.

### Components

Use a component for behaviour attached to many tagged instances (doors, pickups, hazards, spinners). Use a system for game-wide state. Components use the Component package and CollectionService tags.

- Put components in the feature's `Components` folder on the client or the server (the core's are in `src/client/Components` and `src/server/Components`). `ComponentController` and `ComponentService` load every module there.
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
| `ProfileStore` | Server only, used by `DataService` alone. |
| `Replica` | Replicating player data to clients, used by `DataService` and `DataController`; see Player data. |

Promise, Symbol and Signal also arrive as dependencies of Component. Do not add packages that duplicate these, Packet or Replica (no Comm, Net, TypedRemote, ReplicaService, Janitor or Knit) without the user's agreement.

Replica ([MadStudioRoblox/Replica](https://github.com/MadStudioRoblox/Replica)) is not on Wally, so it is vendored unmodified in `vendor/Replica` at commit `9cae236`, with its Apache-2.0 `LICENSE`. It requires itself from fixed paths, so `default.project.json` maps it to `ReplicatedStorage.ReplicaClient`, `ReplicatedStorage.ReplicaShared` and `ServerScriptService.ReplicaServer`; do not move it. `vendor/.luaurc` turns off type checking for it. To update, replace `src/`, `LICENSE` and `README.md` with a newer upstream commit, update the commit above, and run `pnpm run check` and a Play test. Do not use Wally forks of Replica without checking them.

### Networking

- Define a feature's Packet channels in its shared `Packets.luau` (the core's are in `src/shared/Packets.luau`), required at the top of its service: the server errors if a packet is defined after the first frame.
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
- For per-player cleanup, connect to `DataService.PlayerReleasing(player, data)`. It fires just before the session is saved and released, on leave and on shutdown. Write final state directly into `data` there (the one place outside private keys where that is allowed), without yielding. `DataService` is registered first, so on shutdown it is destroyed last: it fires `PlayerReleasing` for every player after your `Destroy` has run, then disconnects all its signals. Connect `PlayerLoaded`/`PlayerReleasing` as bare statements, never in a Trove or a stored handle cleaned in `Destroy`, or the shutdown release will miss you (`tests/lifecycle.luau` checks this; `Harness.shutdown` in `tests/lib/harness.luau` replays it). Other connections (`Changed`, `Players` events, tickers, packets) go in your Trove as usual.
- Check `GetData` for nil in every handler, and never keep the data table across a yield. On the client, show data through `DataController:Observe` so nothing is shown before it loads.
- A feature declares its saved fields in its server `Data.luau`: `Template` (defaults) and `Validate` (true when each of its keys is absent or well formed). Two features cannot own one key. Only core fields go in `src/server/Data/PlayerData.luau`. Add an explicit migration before changing `SchemaVersion`. Never reset progress for invalid data.

### Purchases

`PurchaseService` owns `MarketplaceService.ProcessReceipt`. Nothing else may set it; Roblox allows only one handler.

- **Adding a developer product:** add `[productId] = function(player, services): boolean` to `src/server/Features/Robux/PurchaseService/Products.luau`. Return `true` once the reward is granted, `false` to have Roblox retry later.
- **Grants change only the player's profile data** (through `services.DataService`), such as `services.DataService:AdjustCash(player, 500)`. The receipt ID is recorded in the same profile (`Receipts`), and the purchase is confirmed only after one save contains both, so a crash cannot grant twice or lose a paid reward. Rewards outside the profile (server-wide effects) are not protected this way; ask the user before adding them.
- Grants must not yield, prompt or wait on the player: the receipt is recorded right after the grant returns, and a yield would let a save capture the reward without it. If the player has left or their data is not loaded, the purchase stays pending and Roblox retries it when they next join.
- Robux prompts open from the server: the client sends `PromptOffer`, `OfferService` validates and rate-limits it, then prompts. Never grant from a client request.
- Game passes are not receipts: check ownership with `MarketplaceService:UserOwnsGamePassAsync` on the server (and on `PromptGamePassPurchaseFinished`), not in `Products`.
- Receipt IDs are retained for deduplication. Monitor profile size before adding high-volume purchases; do not prune receipts without a durable replacement ledger.
