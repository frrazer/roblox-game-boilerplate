# Gumdrop: the UI kit contract

The one contract for runtime UI built on the kit in `src/client/UI`. [Theme](../src/client/UI/Theme.luau) holds
every value, [Types](../src/client/UI/Types.luau) and the [facade](../src/client/UI/init.luau) define the API.
Ported from Steal the Speed's Keycap Pop kit with its game content removed; the look is the house candy style.

## The look

- One look, **Gumdrop**: flat, sharp and loud. A menu is a bright blue room between two dark bars. Plates lean and carry
  one light edge, one dark lip and one hard shadow, never a glow or a texture (`Theme.Art`, the `assets/source/ui/plates`
  kit, drawn by its `build.py`). Tabs come out of the screen's left edge, the close key fills its top right corner.
- Words are heavy white capitals with an ink outline and a hard shadow. Set them with `Primitives.Say` only: it translates
  (`UI.Speak`, `Locale.Text`), then puts in capitals, because the font's small letters are not made for menus. A test
  compares a label with `string.upper(...)`.
- Objects are huge: they burst out of their card (`Theme.Look.Bulge`). A card's colour says how rare or generous the thing
  is (`Theme.Tone`: Common, Rare, Epic, Legendary, Deal). One card per page may be the big one (`Hero`), with a red flag, a
  countdown or a discount seal.
- Colour has one meaning everywhere: green is the main action and progress, gold is the current tab or ready to claim, a
  white frame is the selected card, blue is a quiet key, red closes, counts news and marks a deal, grey is off.
- Every icon is house art (`Theme.Icon`, the `assets/source/ui/icons` kit) in one style: a chunky object, a thick even
  outline, three flat tones per colour. No soft shading, no small detail: it must read at 56 px.
- A leaning plate is stretched in three pieces (`Primitives.Dress`): a Roblox nine-slice breaks a slanted edge.
- To reskin a game: change the colours and shapes in `plates/build.py`, run it, upload the images, and change the ids in
  `Theme.Art` and the hex values of `Colour` and `Tone`. No page or component changes.
- **Theme** (`GLOSSARY.md`) is the single file of colours, fonts and sizes. Changing it reopens every Locked
  screen: change Theme, capture every kit screen on the four devices, owner yes, then baselines in the same commit.
  There is no theme selection.

## Phone first: the floors

| Rule | Where it is enforced |
| --- | --- |
| Every tappable thing is a thumb target: hit box >= `Theme.Size.Tap` design px, >= 44 rendered px at the least kit scale | `tests/ui-kit.luau` (Theme floors, Button extents), `tests/e2e/boot-to-menu.luau` (rendered size per device) |
| Essential text >= 14 rendered px (`Theme.Text.Floor`); no `TextScaled` | `tests/ui-kit.luau`, the contract scan |
| Nothing under the notch or the Roblox top bar: kit screens use `ScreenInsets = CoreUISafeInsets` and `IgnoreGuiInset = false`; a menu uses `DeviceSafeInsets` and starts its title right of Roblox's own buttons (`Fit.Core`) | `Primitives.Screen`, `Layout.Window`, boot-to-menu |
| Nothing under the touch controls: HUD keys stay above the Jump button (`Theme.Touch.Jump`, its two PlayerModule sizes) and above the thumbstick's drawn pad (`Layout.Stick`: the input frame's width, the Jump zone's height, bottom-left); on tablet and PC they also stay out of the thumbstick's whole input frame (`Theme.Touch.Thumb`) | `Layout.Keys`, `Layout.Stick`, `tests/ui-kit.luau` (seven profiles), boot-to-menu and the hud scenario (real `TouchGui` rectangles: the Jump button and the stick's shown images, `H.touchControls`) |
| All devices: a menu takes the full screen height and never scrolls. What does not fit goes to the next page (keys in the footer). While one is open the touch controls, the chat and the player list are hidden | `Layout.Window`, `Layout.Grid`, `Layout.Stack`, `UIController`, `tests/ui-kit.luau`, `tests/menus.luau`, `H.checkMenu` in every menu scenario (full height, no scrolling, every text fits, no overlap, on every page) |
| Phones: HUD keys hug the screen edges, never the middle. The first half of the keys is a column on the right edge above the Jump button, the rest a column on the left edge above the thumbstick pad; keys are `Layout.PhoneKey` (shrunk until the key word renders at the text floor, still >= 44 px); a column too short for its keys wraps into a second one beside it (the 281 px-tall Android profile). No key centre in the middle third of the width; the coin counter stays in the top right corner | `Layout.Keys`, `Layout.PhoneKey`, `tests/ui-kit.luau`, the hud scenario |
| All devices: notifications (toasts) and the tutorial card are small (`Theme.Size.Toast`), at the very top and centred, level with Roblox's own buttons (their screens reach the top edge), within the top `Layout.TopBand` of the screen; the coin counter is in the top right corner, where menus have it (`Layout.Top`). The card takes the first slot; toasts stack under it while it shows (`UI.Guide.Watch`), else from the first slot down, newest lowest. Over an open menu there is one toast, on the header, never over the cards or the coins | `Layout.Guide`, `Layout.Toasts`, `tests/notifications.luau`, `tests/Features/Tutorial/tutorial-guide.luau`, the notifications and tutorial scenarios |

One kit scale: `Layout.Scale` fits the screen's safe area against `Theme.Scale.Design` (1280 x 720) within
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
| menus | `UIController/Menu.luau`, the one user of `UI.Shell` | `UI` |
| pages | `Features/<Name>/Page.luau`: cards or rows as data ([architecture.md](architecture.md#menus)) | `UI` for its types |
| screens | `UIController/Screens/*`, `Features/<Name>/Screen.luau`: always-visible layers | `UI` |

Only `Primitives` creates GUI instances. Outside the kit nothing writes a GUI style property (colour, font, text
size, transparency, image, ZIndex) or builds a `UDim`/`UDim2`: pages and screens pass data and the kit lays it out.

## Public API

A feature's menu content is a page returning `UI.CardProps` or `UI.RowProps`; it never touches the components below. They serve
`UIController` and the few always-visible screens.

| API | Use |
| --- | --- |
| `UI.Mount(name, UI.Theme.Layer.<Hud/Modal/Toast>)` | Creates the kit ScreenGui `name`; returns `root` with `Gui`, `Frame` (put components here), `Fit` and `OnFit(callback)` |
| `UI.Button.new{Name?, Text?, Icon?, Price?, Variant?, Size?, Enabled?, Badge?, LayoutOrder?, OnClick?}` | THE key. Variants `Primary` (green, the main action), `Secondary` (quiet, on a card), `Plain` and `Selected` (a tab, a HUD key), `Off` (the options not chosen), `Danger` (red); sizes `S`, `M`, `L`, `Tab`, `Key` (HUD key: icon over its word), `Close`. `Badge = true` is a red dot. `Update(props)` replaces every prop but `Name` and `Size` (a field left out is cleared); a press scales the drawn key and darkens it, never the hit box |
| `UI.Display.new{Name, Icon, Text}` | A value pill (coins). The value label is named `Name` (boot-to-menu finds `Cash`), the pill `<Name>Display`; `SetText`, `Bump` (pop when the value rises) |
| `UI.Dock.new{Root, Top?}` | THE HUD layout: `Add(handle)` keys go down the right edge in order, above the Jump button, wrapping into columns on short screens; on a phone they are a bit smaller (a `DockScale` UIScale) and split between the right edge (first half) and the left edge above the thumbstick; `Top` (a Display) sits in the top right corner, level with Roblox's own buttons |
| `UI.Row.new{Name, Icon?, Title, Text?, Progress?, Input?, Value?, ValueIcon?, Action?, Keys?, Ready?}` | A menu line: icon, title, a Small line or a progress bar, then a value and one key (or several, for a choice). `Input = { Placeholder }` puts a text field in place of title and line; `Action.OnClick(text)` receives what was typed. `Update(props)` replaces every prop but `Name` |
| `UI.Card.new{Name, Icon? or Model?, Title?, Price? or Text?, Was?, Tone?, Hero?, Ribbon?, Timer?, Tag?, Mark?, Dim?, Done?, About?, Note?, Action?}` | One thing of a collection. The whole card is the tap target; selecting it shows `About`, `Note` and `Action` in the menu's footer |
| `UI.Shell.new{Name, Title, OnClose}` | THE menu, built only by `UIController/Menu.luau`: header (title, coins, close key), a rail of tabs at the left from two up, the body, and a footer with the page keys, then what is selected and its one action, or the page's `Status` under rows. It lays out cards (`Layout.Cards`) or rows (`Layout.Stack`), matches them by `Name` so rendering again keeps instances and typed text, and remembers the page and the selection of each tab |
| `UI.Toasts.new{Root, Max?}` | THE notification stack on a `Theme.Layer.Toast` screen: `Show(text, kind?)` drops a plate as wide as its words, with a coloured block and icon (`Theme.Notice`), into the top-centre stack of `Layout.Toasts` (newest lowest; never takes taps) and returns its handle: `Leave` sends it back up, `Destroy` removes it and reflows the rest; past the screen's capacity (or `Max`) the oldest goes. `SetMenu(open)` moves it to an open menu's header. The screen owns the timing |
| `UI.Guide.new{Root}` | THE tutorial overlay on a `Theme.Layer.Toast` screen (so it shows over menus): `Show(card)` draws the small card (`GuideCard`: `Icon`, `Title`, `Text`; nil hides it) at `Layout.Guide`, at the very top (toasts move under it while it shows); `Point(target, avoid?)` puts the gold arrow beside a key on any kit screen, clear of `avoid` and the touch controls (nil hides it; call again when the target moves). Neither takes taps; the screen decides what to show |
| `UI.Layout` | Pure geometry (`Scale`, `Fit`, `JumpPx`, `Thumb`, `Stick`, `PhoneKey`, `Keys`, `Top`, `Window`, `Grid`, `Cards`, `Stack`, `TopBand`, `Toasts`, `Guide`, `Pointer`, `Overlaps`), tested headlessly |
| `UI.Motion` | `SetReduced` (SettingsController only), `IsReduced`, `Tween`, `Press`, `Pop`; reduced motion lands every change at once |
| `UI.Spoken(text)` | How a text reads on screen now (to find a key by its word) |
| `UI.Speak(how)` | How the kit shows every word it is given (`UIController`: translated, in capitals); says again what is on screen |
| `UI.Theme` | Read-only values for the rare screen decision (a layer, an icon name) |

Every handle has `Instance` (for parenting and lifecycle only, never restyling) and `Destroy()`; each component
cleans its connections and children with Trove.

## The main menu

`Screens/Hud.luau` is the reference kit screen: `UI.Mount("Hud", ...)`, a `Cash` Display as the Dock's Top, then one
key per `Config/Menus` entry that has a `Key` and at least one page, in that order: `ShopButton`, `InventoryButton`
("Items"), `RewardsButton` and `SettingsButton`. A key is named `<Menu>Button`, which the tutorial arrow (`Features/Tutorial/Config.luau` `Target`) and the
scenarios look up; its red dot means one of its pages has news (the shop until it is opened once). The Hud names no menu: change `Config/Menus.luau`.

## Add a component

1. Read the nearest component and `Types.luau` first; reuse Button, Card, Row and Shell before adding anything.
2. Draw only with `Primitives` and Theme values; a new value goes into Theme (an owner-visible change).
3. Add its type to `Types.luau`, export it from the facade, and audit it in `tests/ui-kit.luau` (built in Lune:
   Kit tags, Theme fonts and sizes, tap-size hit boxes, behaviour).
4. Run `pnpm run check`; engine proof is the screen's scenario on the four devices (`docs/testing.md`).

## Contract scan

`pnpm run ui:check` (part of `pnpm run check`) holds every file of `src/client/` to these rules. Only the loading
screen (`src/first`) is outside: it runs before the kit exists. `scripts/ui-scan.test.mjs` holds a fixture per rule.
There is no allowlist: fix the code or extend the kit.

| Rule | Fails on |
| --- | --- |
| ui-construction | `Instance.new` of a GUI class outside `UI/Primitives`; any computed `Instance.new` or `:Clone` in the kit |
| ui-internals | Outside the kit, requiring anything but `UI` or `UI/Types`; a dynamic require |
| ui-layer-graph | A kit import up the layer table, an import cycle, a dynamic require in the kit |
| ui-values | In the kit outside Theme: `Color3`/`Font` constructors, `rbxasset` ids, hex colours, nonzero `TweenInfo` times, numeric size writes over 1. Outside the kit: GUI style property writes, `UDim`/`UDim2` construction |
| ui-metrics | `TextScaled = true` anywhere; a nonzero pixel literal in a `UDim`/`UDim2` in `Components/` or `Shell/` |
| ui-theme | Theme selection (`Themes`, `ThemeOrder`, `DefaultTheme`, `SetTheme`); a Theme without its `Name` |
| ui-motion | `TweenService:Create` in the kit outside `UI/Motion` |
| ui-colour | In any client file outside the kit, a constant `Color3` or `BrickColor` (every argument a literal, so also inside `ColorSequence.new`). World colours (highlights, beams, placeholder parts) are `UI.Theme.World` tokens; a colour computed from data passes |
| ui-menu | `UI.Shell` used anywhere but `UIController/Menu.luau`: a menu is a `Config/Menus` entry filled by pages |
