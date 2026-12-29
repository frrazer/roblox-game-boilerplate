# HUD and settings

Goal: a phone-first main menu, and a Settings menu where players change music, sound effects and graphics; both
built only from the kit (`docs/design-system.md`) and the settings saved with the player's profile.

## HUD

`UIController/Screens/Hud.luau` (core): the `Cash` coin counter top-centre and the Dock of menu keys, one per
`Config/Menus` entry with a `Key`: `ShopButton` (SALE badge until the shop is opened once), `InventoryButton`,
`RewardsButton`, `SettingsButton` ([design system](../design-system.md#the-main-menu)). The key names are what the
tutorial arrow and the scenarios look up.

## Settings

`src/client/Features/Settings/Page.luau`, the Settings menu's page. One row per setting, each with one key named
`Change`:

| Row | Saved key (`PlayerData.Settings`) | Key | Applied by |
| --- | --- | --- | --- |
| `Music` | `MusicVolume` (0..1, default 0.5) | steps Off, 25%, 50%, 75%, 100%, then wraps; a value between levels steps to the next one up | `SoundController` |
| `Effects` | `SfxVolume` (0..1, default 0.8) | same | `SoundController` |
| `Graphics` | `LowGraphics` (0/1) | High / Low: Low turns off global shadows and Lighting post-effects | `SettingsController` |
| `Motion` | `ReduceMotion` (0/1) | Off / On: kit motion lands at once | `SettingsController` (`UI.Motion.SetReduced`) |

- A tap sends `SetSetting(key, value)`. The server (`SettingsService:Set`) stores only what
  `PlayerData.CleanSetting` accepts (known key, a number, volumes clamped to 0..1, toggles rounded to 0/1) through
  `DataService:Set`, so it is saved with the profile. `SetSetting` is rate-limited by Packet on the server (10 per
  second per player) before the handler runs.
- The key redraws from the replicated value, never optimistically: what it shows is what the server stored.
  Before the data loads a key shows `...` and is disabled.
- Opening Settings goes through `UIController:Open`, which sends `ScreenOpened` to `TelemetryService`
  (every `Config/Menus` name is allowed): `[Analytics] screen Settings` in Studio.

## Tests

- Headless: `tests/Features/Settings/settings.luau`: the real `SettingsService` over the real `DataSessions` and `PlayerData`, with a
  fake ProfileStore keeping each save as JSON: cleaned and rejected writes, a leave and a join on a new server
  bring back the same values, an old save without a key reconciles to its default, `SetSetting` keeps its
  `RateLimit`.
- Studio, `--@ devices all`: `tests/e2e/hud.luau` (named keys in Dock order, thumb size, safe area, clear of the
  touch controls, SALE badge, capture `hud`) and `tests/e2e/Settings/settings.luau` (opens Settings with a tap on the Hud
  key, checks the Shell on the device and `[Analytics] screen Settings`, sets per-device values, capture
  `settings`, then stops Play and checks the session-end report). Each device run is a new Play, so it rejoins and checks
  the previous run's values; run the whole scenario. With Studio mock data (no API access) values reset every Play,
  so the rejoin is reported as not verified. Both tap keys with `VirtualInput`.
- Live only: a real rejoin on a published test universe (docs/release.md), real-device touch.

In Studio, the client mutes game audio at startup, including sounds created later. Set the boolean attribute `Workspace.StudioSound` to `true` for an audio test. Changing it during Play toggles output while the Music and Effects sliders keep their saved values. Published clients always use the player’s volume settings.
