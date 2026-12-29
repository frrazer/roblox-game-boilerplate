# Shop

Players buy coin items, Robux developer products and game passes in one kit-built shop; every reward is granted
once by the server and every purchase is reported.

Scenario: `shop` (`--@ devices all`). Headless: `tests/shop.luau`, `tests/purchases.luau`.

## Screen

`Screens/Shop.luau` on the kit Shell (Gold band, Shop icon), built only from `UI.Shell` and `UI.Row`
([design system](../design-system.md)). The body holds one section per kind of offer, a header Row then one Row
per offer, each with one trailing key:

| Section (Row name) | Rows | Key |
| --- | --- | --- |
| `DealSection` (only while an item is on deal) | `Deal`: today's item at `-GameConfig.ShopDealDiscount`, with the real time left in the UTC day | as an item |
| `ItemsSection` | `Item_<Id>` per `Config/ShopCatalog` item (`Random` items hidden unless `ComplianceService` allows them) | coin price (Gold), `Need N` (Danger, notifies), `Owned` (disabled) |
| `ProductsSection` | `Product_<Name>` per `Monetization.CoinPacks` developer product, badge and bonus as its line | Robux price (Primary), `Soon` |
| `PassesSection` | `Pass_<Name>` per `Monetization.GamePasses`, its description as its line | Robux price, `Soon`, `Owned` (disabled) |

- Robux prices come from `MarketplaceService:GetProductInfoAsync` on the client (the player's localized price),
  never from config. A placeholder id (0) or a price Roblox did not return shows `Soon` and only notifies.
- Copy stays calm (no urgency, no fake timers): the deal countdown is the real UTC day boundary.
- The kit has no tab component; sections in one scrolling body replace the old tabs. A tab strip would be a kit
  extension (integrator).

## Server

| Request | Packet (limit) | Validation |
| --- | --- | --- |
| Buy a coin item | `BuyItem(itemId, shown price)` (5/1 s) | `ShopService:Buy`: per-player shop budget (6 per 3 s), data loaded, regional policy, `Purchasing.Check` (known item, not owned, enough coins at the server's deal price), shown price not below the server's (`PriceChanged`); charge and grant in one frame |
| Prompt a Robux offer | `PromptOffer(kind, name)` (3/2 s) | `ShopService:Prompt`: same budget, `Offers.Check` (kind `Product` or `Pass`, known name, id not a placeholder, pass not owned), then `PromptProductPurchase` / `PromptGamePassPurchase` from the server |

A refusal returns `(false, reason)` (`TooFast`, `Soon`, `UnknownOffer`, `AlreadyOwned`, `NotEnoughCash`, ...) and the
screen notifies it. A prompt never grants anything:

- **Developer products:** `PurchaseService` owns `ProcessReceipt`. It refuses malformed receipts, grants only a
  `PurchaseId` the profile has not recorded, records the id in `Receipts` in the same frame as the grant, and
  returns `PurchaseGranted` only once a save holds both (`WaitForSave`). A replay or a concurrent delivery of the
  same receipt grants nothing more. Grants live in `PurchaseService/Products.luau`.
- **Game passes:** `GamePassService` reads ownership from Roblox on the server (`UserOwnsGamePassAsync` on join,
  with retries) and on the server-side `PromptGamePassPurchaseFinished`, re-checked before granting. It caches
  `Pass_<Name>`; read it with `GamePassService:Owns(player, name)`.

## Reporting

Every purchase is reported once, when granted, through `TelemetryService:Purchase(player, kind, sku, price)`:
custom event `Purchase`, value = price paid, fields 01 kind (`Item`, `Product`, `GamePass`), 02 sku (item id,
product id, pass name), 03 currency (`Coins` or `Robux`). Studio prints `[Analytics] purchase <kind> <sku> <price>
<currency>`. Coin purchases still also report the coin economy sink and the `Shop` funnel step `Purchased`.

## Config

- `Config/Monetization.luau`: every id is a **placeholder** (0). `tests/shop.luau` fails if a real id ships in the
  starter. A game creates its passes and products on the Creator Dashboard of each experience (test and prod
  differ, [release.md](../release.md)) and pastes the ids; creating offers needs the owner's authorization.
- `Config/ShopCatalog.luau` (coin items), `GameConfig.ShopDealDiscount`.

## Test

- Studio: `/cash 100`, open the Shop, buy an item (Owned, coins drop by the deal price when on deal); every Robux
  key reads `Soon`; `/pass DoubleCoins` turns its row to Owned.
- Live only (test universe): real prompts, localized prices, receipt replay across servers, pass ownership after
  rejoin.
