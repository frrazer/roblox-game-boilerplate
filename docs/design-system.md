# Gumdrop: the UI kit contract

The one contract for runtime UI built on the kit in `src/client/UI`. [Theme](../src/client/UI/Theme.luau) holds
every value, [Types](../src/client/UI/Types.luau) and the [facade](../src/client/UI/init.luau) define the API.
Ported from Steal the Speed's Keycap Pop kit with its game content removed; the look is the house candy style.

## The look

- One look, **Gumdrop**: glossy flat keycaps (a top-lit face, a cocoa outline, a white gloss band and a short
  streak) and cream panels with one thick cocoa outline and a hard drop edge. Lemon, tangerine, bubblegum, mint
  and sky on cream, cocoa ink. Never flat or grey: a disabled key keeps its shape and greys its face.
- Colour on a key means its action; a category is its icon. A menu's title band carries the menu's colour
  (`Theme.Menu.Colours`). White text gets a cocoa stroke on colour keys; light faces (gold, cream) take cocoa text.
- **Theme** (`GLOSSARY.md`) is the single file of colours, fonts and sizes. Changing it reopens every Locked
  screen: change Theme, capture every kit screen on the four devices, owner yes, then baselines in the same commit.
  There is no theme selection.

## Phone first: the floors

| Rule | Where it is enforced |
| --- | --- |
| Every tappable thing is a thumb target: hit box >= `Theme.Size.Tap` design px, >= 44 rendered px at the least kit scale | `tests/ui-kit.luau` (Theme floors, Button extents), `tests/e2e/boot-to-menu.luau` (rendered size per device) |
| Essential text >= 14 rendered px (`Theme.Text.Floor`); no `TextScaled` | `tests/ui-kit.luau`, the contract scan |
| Nothing under the notch or the Roblox top bar: kit screens use `ScreenInsets = CoreUISafeInsets` and `IgnoreGuiInset = false` | `Primitives.Screen`, boot-to-menu |
| Nothing under the touch controls: HUD keys stay above the Jump button (`Theme.Touch.Jump`, its two PlayerModule sizes) and above the thumbstick's drawn pad (`Layout.Stick`: the input frame's width, the Jump zone's height, bottom-left); on tablet and PC they also stay out of the thumbstick's whole input frame (`Theme.Touch.Thumb`); a menu panel keeps the Jump button's width free at both sides | `Layout.Keys`, `Layout.Stick`, `Layout.Panel`, `tests/ui-kit.luau` (seven profiles), boot-to-menu and the hud scenario (real `TouchGui` rectangles: the Jump button and the stick's shown images, `H.touchControls`) |
| Phones (safe height under `Theme.Scale.Phone`, the phone and android profiles): every menu panel (`UI.Shell`: daily, quests, shop, settings, inventory, leaderboard) takes the full safe-area height, top to bottom, Android exactly like iPhone | `Layout.Panel`, `tests/ui-kit.luau`, the daily scenario |
| Phones: HUD keys hug the screen edges, never the middle. The first half is a column on the right edge above the Jump button, the rest a column on the left edge above the thumbstick pad; keys are `Layout.PhoneKey` (shrunk until the key word renders at the text floor, still >= 44 px); a column too short for its keys wraps into a second one beside it (the 281 px-tall Android profile: 2 + 1 per edge). No key centre in the middle third of the width; the coin counter stays top-centre | `Layout.Keys`, `Layout.PhoneKey`, `tests/ui-kit.luau`, the hud scenario |
| All devices: notifications (toasts) and the tutorial card are small (`Layout.SmallWidth`, two thirds of a menu panel at most), at the top and centred, under the coin counter and under an open menu's title band (never over a menu title or close key), within the top `Layout.TopBand` of the screen. The card takes the first slot; toasts stack under it while it shows (`UI.Guide.Watch`), else from the first slot down, newest lowest | `Layout.Guide`, `Layout.Toasts`, `tests/notifications.luau`, `tests/tutorial-guide.luau`, the notifications and tutorial scenarios |

One kit scale: `Layout.Scale` fits the screen's safe area against `Theme.Scale.Design` (1600 x 900) within
`Theme.Scale.Range`; every size in Theme is design px at scale 1. A short screen reflows (more key columns)
before anything shrinks under a floor.

## Layers and imports

| Layer | Modules | May require |
| --- | --- | --- |
| 0 | `Theme`, `Types` | nothing (Types: nothing) |
| 1 | `Primitives`, `Motion`, `Layout`, `Scale` | layer 0, house packages (Trove) |
| 2 | `Components/*` | layers 0-1, other components (acyclic) |
| 3 | `Shell/*` | layers 0-2 |
| 4 | `init` (the facade `UI`) | everything below |
| screens | `UIController/Screens/*` built on the kit | `UI` and `UI.Types` only |

Only `Primitives` creates GUI instances. Outside the kit nothing writes a GUI style property (colour, font, text
size, transparency, image, ZIndex) or builds a `UDim`/`UDim2`: screens pass data and the kit lays it out.

## Public API

A screen keeps its data, packets and busy logic and declares its content with these.

| API | Use |
| --- | --- |
| `UI.Mount(gui, UI.Theme.Layer.<Hud/Modal/Toast>)` | Adopts the screen's authored ScreenGui (an empty `assets/ui/<Name>.model.json`) as a kit screen; returns `root` with `Frame` (put components here), `Fit` and `OnFit(callback)` |
| `UI.Button.new{Name?, Text?, Icon?, Variant?, Size?, Enabled?, Badge?, LayoutOrder?, OnClick?}` | THE keycap. Variants `Primary` (mint), `Secondary` (cream), `Danger` (red), `Gold`, `Blue`, `Orange`, `Pink`; sizes `M`, `L` (icon and word on a pill), `Key` (HUD key: icon over its word), `Close` (round red key, full tap hit box). `Update(patch)` merges (`Badge = ""` clears it); a press scales the drawn key and darkens it, never the hit box |
| `UI.Display.new{Name, Icon, Text}` | A value pill (coins). The value label is named `Name` (boot-to-menu finds `Cash`), the pill `<Name>Display`; `SetText`, `Bump` (pop when the value rises) |
| `UI.Dock.new{Root, Top?}` | THE HUD layout: `Add(handle)` keys go down the right edge in order, above the Jump button, wrapping into columns on short screens; on a phone they are a bit smaller (a `DockScale` UIScale) and split between the right edge (first half) and the left edge above the thumbstick; `Top` (a Display) sits top-centre, shifted clear of the keys |
| `UI.Row.new{Name?, Icon?, Title, Text?, Action?, LayoutOrder?}` | A menu row: icon, title, a Small line, one trailing Button (`Action` is its props); `Update(patch)` merges only the fields given (`RowPatch`, every field optional) |
| `UI.Shell.new{Gui, Title, Icon?, Colour?, OnClose}` | THE menu: scrim, cream panel (`Layout.Panel`), coloured title band with icon, title and the close key, scrolling body. `Add(handle)`, `Clear`, `SetTitle`, `Open`, `Close`, `Destroy`. A colour outside `Theme.Menu.Colours` is refused |
| `UI.Toasts.new{Root, Max?}` | THE notification stack on a `Theme.Layer.Toast` screen: `Show(text)` adds a small cream card (two Small lines, never takes taps) at the top-centre stack of `Layout.Toasts` (newest lowest) and returns its handle; destroying it reflows the rest; past the screen's capacity (or `Max`) the oldest goes. The screen owns the timing |
| `UI.Guide.new{Root}` | THE tutorial overlay on a `Theme.Layer.Toast` screen (so it shows over menus): `Show(card)` draws the small card (`GuideCard`: `Icon`, `Title`, `Text`; nil hides it) at `Layout.Guide`, top-centre under the coin counter (toasts move under it while it shows); `Point(target, avoid?)` puts the gold arrow beside a key on any kit screen, clear of `avoid` and the touch controls (nil hides it; call again when the target moves). Neither takes taps; the screen decides what to show |
| `UI.Layout` | Pure geometry (`Scale`, `Fit`, `JumpPx`, `Thumb`, `Stick`, `PhoneKey`, `Keys`, `Top`, `Panel`, `SmallWidth`, `TopBand`, `Toasts`, `Guide`, `Pointer`, `Overlaps`), tested headlessly |
| `UI.Motion` | `SetReduced` (SettingsController only), `IsReduced`, `Tween`, `Press`, `Pop`; reduced motion lands every change at once |
| `UI.Theme` | Read-only values for the rare screen decision (a layer, an icon name) |

Every handle has `Instance` (for parenting and lifecycle only, never restyling) and `Destroy()`; each component
cleans its connections and children with Trove.

## The main menu

`Screens/Hud.luau` is the reference kit screen: `UI.Mount` on the `Hud` ScreenGui, a `Cash` Display as the Dock's
Top, then the keys in order: the playtime gift (`GiftButton`, mint while counting down, gold with "Claim!" when
ready), `ShopButton` (gold, SALE badge until the shop is opened once), `InventoryButton` (tangerine, "Items"),
`DailyButton` (bubblegum), `RewardsButton` (sky) and `SettingsButton` (cream). The key names are what the tutorial
arrow (`Config/Tutorial.luau` `Target`) and the scenarios look up. The modal screens (Shop, Settings, ...) are still
authored models; each moves onto `UI.Shell` on its own ticket.

## Add a component

1. Read the nearest component and `Types.luau` first; reuse Button, Row and Shell before adding anything.
2. Draw only with `Primitives` and Theme values; a new value goes into Theme (an owner-visible change).
3. Add its type to `Types.luau`, export it from the facade, and audit it in `tests/ui-kit.luau` (built in Lune:
   Kit tags, Theme fonts and sizes, tap-size hit boxes, behaviour).
4. Run `pnpm run check`; engine proof is the screen's scenario on the four devices (`docs/testing.md`).

## Contract scan

`node scripts/ui-scan.mjs` checks the whole tree; `--kit` only the kit and the screens that require it.
`scripts/ui-scan.test.mjs` (run by `pnpm run check`) holds a fixture per rule and requires the real kit scope to
be clean. There is no allowlist: fix the code or extend the kit.

| Rule | Fails on |
| --- | --- |
| ui-construction | `Instance.new` of a GUI class outside `UI/Primitives`; any computed `Instance.new` or `:Clone` in the kit |
| ui-internals | Outside the kit, requiring anything but `UI` or `UI/Types`; a dynamic require |
| ui-layer-graph | A kit import up the layer table, an import cycle, a dynamic require in the kit |
| ui-values | In the kit outside Theme: `Color3`/`Font` constructors, `rbxasset` ids, hex colours, nonzero `TweenInfo` times, numeric size writes over 1. Outside the kit: GUI style property writes, `UDim`/`UDim2` construction |
| ui-metrics | `TextScaled = true` anywhere; a nonzero pixel literal in a `UDim`/`UDim2` in `Components/` or `Shell/` |
| ui-theme | Theme selection (`Themes`, `ThemeOrder`, `DefaultTheme`, `SetTheme`); a Theme without its `Name` |
| ui-motion | `TweenService:Create` in the kit outside `UI/Motion` |
| ui-colour | Any file under `src/client/` outside the kit, kit scope or not: a constant `Color3` or `BrickColor` (every argument a literal, so also inside `ColorSequence.new`). World colours (highlights, beams, placeholder parts) are `UI.Theme.World` tokens; a colour computed from data passes |

## Contract scan in check

`pnpm run check` runs the scan on the kit scope (`pnpm run ui:check`, `node scripts/ui-scan.mjs --kit`) and fails on
any finding there. The kit scope is `src/client/UI/**` plus every file that requires the facade `UI`: a screen
enters the scan the moment it adopts the kit, and from then on every rule in the table above applies to it. The
older authored screens and the loading screen are out of scope until they are rebuilt on the kit, not
allowlisted. `ui-colour` is the exception: it fails on every client file, in the kit scope or not. `node scripts/ui-scan.mjs` (whole tree) lists what they still have to fix.
