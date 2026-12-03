# Leaderboard and notifications

Goal: players see a global top list (a world board and a kit menu) and short in-game notifications, both built
on the kit (`docs/design-system.md`); notifications never cover the touch controls on a phone.

## Leaderboard

- **Server:** `LeaderboardService` writes each player's `GameConfig.Leaderboard.Stat` to an OrderedDataStore
  (only when it changed) and reads the top every `RefreshSeconds`, plus a final write when a player leaves. It
  publishes the ranked list as JSON `{ UserId, Name, Value, Rank }` in the ReplicatedStorage attribute
  `Leaderboard`, and each player's own rank in their `LeaderboardRank` attribute (0 when off the board). Without
  DataStore access (unpublished Studio) the list holds this server's players only.
- **Ranking rules** (`LeaderboardService/Ranking.luau`, pure):

  | Rule | Behaviour |
  | --- | --- |
  | Order | Highest value first; a live value replaces the stored one for the same player |
  | Ties | Ordered by UserId (the same on every server); tied players share a rank, the next takes its position (1, 2, 2, 4) |
  | Top-N | At most `GameConfig.Leaderboard.Size` rows; a tie across the cut keeps the lower UserId; none under size 1 |
  | Invalid | Rows without a numeric UserId or a finite numeric value are dropped (a broken live value keeps the stored row) |
  | Self rank | `Ranking.Find`: the player's shared rank, or none when off the board |

- **World board:** `Components/Leaderboard.luau` fills every part tagged `Leaderboard` (medals for ranks 1-3) and
  adds a `View all` ProximityPrompt (`OpenLeaderboard`) at the foot of its front face: the menu's entry point.
- **Menu:** `Screens/Leaderboard.luau` on `UI.Shell` (gold band, star icon): `SelfRow` first (`You are #N` or
  `Not in the top N yet`, with the player's own value), then one `Rank<i>` row per board entry (`#rank  Name`,
  a star for ranks 1-3, `(you)` on the player's row), or `EmptyRow`. It only shows what the server ranked.
  `Leaderboard` is on the `TelemetryService` `SCREENS` allowlist. `assets/ui/Leaderboard.model.json` is an empty
  ScreenGui (from `assets/source/ui/shop/build_ui.py`).
- **Player list:** `LeaderstatsService` mirrors `Cash` as the `Coins` leaderstat.

## Notifications

- `NotificationService:Send(player, text)` on the server (the `Notify` packet), `UIController:Notify(text)` or
  `context.Notify(text)` on the client.
- `Screens/Notifications.luau` mounts the empty `Notifications` ScreenGui on `Theme.Layer.Toast` and shows each
  text with the kit's `UI.Toasts` stack for 3 s, at most 4 at once. A toast is a cream card with up to two lines
  of Small text; it never takes taps.
- **Placement** (`Layout.Toasts`, pure): low on the screen, newest at the bottom, centred in the free band: right
  of the thumbstick's input frame and left of the Jump button on touch, left of the HUD key column, and under the
  top of the Jump zone on touch (the HUD keys stay above it) or in the lower half without touch. Past the screen's
  capacity the oldest toast goes: 2 at once on the phone profiles, 4 on tablet and PC.

## Tests

- Headless: `tests/leaderboard.luau` (every ranking rule, then the real service publishing ranks and each
  player's `LeaderboardRank`); `tests/notifications.luau` (`Layout.Toasts` on the four `qa/devices.json`
  profiles: inside the safe area, clear of the Jump button, the thumbstick frame, the HUD keys and the coin
  counter, two-line readable text; then `UI.Toasts` built in Lune: newest lowest, oldest dropped, reflow).
- Studio, `--@ devices all`: `tests/e2e/leaderboard.luau` (ranked board and own rank published, walks to the
  board and triggers its prompt, checks the Shell and the rows, capture `leaderboard`, `[Analytics] screen
  Leaderboard`, closes) and `tests/e2e/notifications.luau` (three `/notify` toasts, measured against the real
  `TouchGui` Jump button and thumbstick frame, the Hud keys and the counter, capture `toasts`). Not yet run live;
  the `/notify` send through `TextChannel:SendAsync` from a scenario step is unproven.
- Live only: the cross-server board on a published test universe, real-device touch controls.
