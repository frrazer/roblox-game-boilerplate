# First-minute tutorial

A new player is walked through the core loop in their first minute: move, grab a coin, equip a pet, open the
shop. A returning player never sees it again.

Scenario: `tutorial` (`--@ devices all`). Headless: `tests/tutorial.luau` (rules and service, rejoin),
`tests/tutorial-guide.luau` (card and arrow geometry on the four devices, the kit Guide).

## Steps

`Config/Tutorial.luau`, in order. A step done early counts (opening the shop first ticks Open the Shop); the card
always shows the first open one.

| Id (saved) | Card | Done when (server) | Arrow | Funnel step |
| --- | --- | --- | --- | --- |
| `Move` | Move: "Walk with W A S D" / touch "Drag the stick" | the character walked `MoveDistance` (8) studs horizontally from where it stood (`TutorialService` checks every 0.25 s; a respawn starts the count over) | none | `Moved` |
| `FirstCoin` | Grab a coin: "Follow the beam" | a coin pickup (`Coin.luau` calls `Reached`) | a gold beam from the character to the nearest coin | `FirstCoin` |
| `EquipPet` | Equip your Pup: "Items, then Equip" | one more pet follows than before (PetService saved `Pets`) | the Hud `InventoryButton`; with Items open, its first `Equip` key | `EquippedPet` |
| `OpenedShop` | Open the Shop: "Tap the Shop key" | the `ShopOpened` packet | the Hud `ShopButton` | `OpenedShop` |

- **The pet.** The starter Pup (`Pets/Config.StarterPet`) is granted and already following on the first join, so
  there is nothing to equip. When `EquipPet` starts and every owned copy already follows, the step's `Pet` (a Pup)
  is given once through `PetService:Grant`, recorded as `PlayerData.Tutorial.PetGiven` in the same frame. Items
  then lists a second Pup with an Equip key; two Pups follow afterwards.
- **The finish.** When every step is done the server pays `Reward` (25) coins once, saves `Done` in the same
  frame, logs economy `Source` `Onboarding` `Tutorial` and funnel `TutorialDone`, and notifies "Tutorial complete".
- **Trust.** `Move` reads the character's replicated position and `OpenedShop` a client event: fine for tutorial
  steps (no reward of their own, once per account). Never pay a large reward for a client-reported milestone.

## Saved state and returning players

`PlayerData.Tutorial` holds the done step ids, `PetGiven` and `Done`. `Done` ends the tutorial for good: on every
later join the `TutorialStep` attribute is `Done` at once, nothing is watched, given or reported. A player who left
mid-way resumes at the first open step on the next join (the pet is not given twice).

## Screen

`Screens/Tutorial.luau` on the kit `UI.Guide` ([design system](../design-system.md)), a `Theme.Layer.Toast`
screen (`assets/ui/Tutorial.model.json` is an empty ScreenGui). The server publishes the current step id, or
`Done`, as the `TutorialStep` player attribute; the screen only shows it.

- **Card:** icon, title and hint, placed by `Layout.Guide` in the toast band: right of the thumbstick, left of the
  Jump button and the HUD keys, inside the safe area. It steps aside while a menu (any `Theme.Layer.Modal` screen)
  is open and for 3 s after a notification, so it never overlaps a menu or a toast.
- **Arrow:** a gold arrow placed by `Layout.Pointer` beside the step's key, on the first free side (left, below,
  above, right) clear of the other Hud keys, the coin counter, the card and the touch controls. A key boxed in by
  others (the phone's two-column key grid) gets the arrow on its own top-left corner, pointing in. Inside Items it
  points at the first `Action` key reading `Equip`. Neither card nor arrow takes taps.

## Analytics

Each step reports its funnel step once through `TelemetryService:Onboarding` (never `AnalyticsService` directly):
`Moved`, `FirstCoin`, `EquippedPet`, `OpenedShop`, then `TutorialDone`. The onboarding list is append-only, so the
step numbers are 5, 2, 6, 3, 7 (after `Joined` 1 and `FirstPurchase` 4); the Studio console prints
`[Analytics] onboarding <n> <step>`. `SessionEnd` carries the last onboarding step as the departure point.

## Change it

- **Text or icons:** edit the step in `Config/Tutorial.luau` (`Icon` is a `Theme.Icon` name). `tests/tutorial-guide.luau`
  fails if a title or hint no longer fits the card on the smallest device.
- **Add a step:** add `{ Id, Funnel, Title, Text, TouchText?, Icon, Target?, Inside?, Pet? }` at its place, append its
  `Funnel` name to `ONBOARDING` in `TelemetryService.luau`, and call `services.TutorialService:Reached(player, "<Id>")`
  where it happens (add `TutorialService` to that system's Dependencies), or detect it in `TutorialService`.
- **Test:** `/reset` starts it over (it also clears pets; the tutorial gives the Pup back at `EquipPet`).

## Remove

Delete `TutorialService.luau` and its registry line, `Screens/Tutorial.luau` and its `UIController` line,
`Config/Tutorial.luau`, `Utils/TutorialSteps.luau`, the `TutorialService` calls and Dependencies in `Coin.luau`
(`ComponentService`), `ShopService`, `DailyRewardService` and `InventoryService`, `ui/Tutorial.model.json`
(`build_ui.py`), `Tutorial` in the `TelemetryService` `SCREENS` list, both suites and their lines in `tests/run.luau`,
`tests/e2e/tutorial.luau` and its `qa/affected.json` entry. `PlayerData.Tutorial` can stay (old saves keep it
harmlessly). `UI.Guide` stays in the kit.
