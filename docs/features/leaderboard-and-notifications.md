# Leaderboard and notifications

Goal: players see a global top list (a world board and a kit menu) and short in-game notifications, both built
on the kit (`docs/design-system.md`); notifications never cover the touch controls on a phone.

## Leaderboard

- **Server:** `LeaderboardService` writes each player's `Stat` (`src/shared/Features/Leaderboard/Config.luau`) to an OrderedDataStore
  (only when it changed) and reads the top every `RefreshSeconds`, plus a final write when a player leaves. It
  publishes the ranked list as JSON `{ UserId, Name, Value, Rank }` in the ReplicatedStorage attribute
  `Leaderboard`, and each player's own rank in their `LeaderboardRank` attribute (0 when off the board). Without
  DataStore access (unpublished Studio) the list holds this server's players only.
- **Ranking rules** (`LeaderboardService/Ranking.luau`, pure):

  | Rule | Behaviour |
  | --- | --- |
  | Order | Highest value first; a live value replaces the stored one for the same player |
  | Ties | Ordered by UserId (the same on every server); tied players share a rank, the next takes its position (1, 2, 2, 4) |
  | Top-N | At most `Config.Size` rows; a tie across the cut keeps the lower UserId; none under size 1 |
  | Invalid | Rows without a numeric UserId or a finite numeric value are dropped (a broken live value keeps the stored row) |
  | Self rank | `Ranking.Find`: the player's shared rank, or none when off the board |

- **World board:** `src/client/Features/Leaderboard/Components/Board.luau` fills every part tagged `Leaderboard` (medals for ranks 1-3) and
  adds a `View all` ProximityPrompt (`OpenLeaderboard`) at the foot of its front face: the menu's entry point.
- **Menu:** `src/client/Features/Leaderboard/Page.luau`, a menu with no HUD key: `SelfRow` first (`You are #N` or
  `Not in the top N yet`, with the player's own value), then one `Rank<i>` row per board entry (`#rank  Name`,
  a star for ranks 1-3, `(you)` on the player's row), or `EmptyRow`. It only shows what the server ranked.
- **Player list:** `LeaderstatsService` mirrors `Cash` as the `Coins` leaderstat.

## Notifications

- `NotificationService:Send(player, text, kind?)` on the server (the `Notify` packet), `UIController:Notify(text, kind?)`
  or `context.Notify(text, kind?)` on the client. Kinds (`Theme.Notice`, colour and icon): `Info` (default), `Good`,
  `Reward`, `Win`, `Bad`. The answer to a page's `Request` picks its own from its success and its sound.
- `UIController/Screens/Notifications.luau` (core) mounts `Notifications` on `Theme.Layer.Toast` and shows each text with
  the kit's `UI.Toasts` for 3 s, one at a time: those that come together wait their turn (3 at most, the oldest is
  dropped past that) and each shows for 1.4 s while others wait. A toast is as wide as its words, on up to two lines, drops from
  the screen's top edge and goes back up; it never takes taps.
- **Placement** (`Layout.Toast`, pure): at the very top, centred, level with Roblox's own buttons; the tutorial card steps
  aside meanwhile. With a menu open, on its header.

## Tests

- Headless: `tests/Features/Leaderboard/leaderboard.luau` (every ranking rule, then the real service publishing ranks and each
  player's `LeaderboardRank`); `tests/notifications.luau` (`Layout.Toast` on the four `qa/devices.json`
  profiles: inside the safe area, clear of the Jump button, the thumbstick frame, the HUD keys and the coin
  counter, two-line readable text; then `UI.Toasts` built in Lune: one at a time; and the real screen: those that come together follow each other).
- Studio, `--@ devices all`: `tests/e2e/Leaderboard/leaderboard.luau` (ranked board and own rank published, walks to the
  board and triggers its prompt, checks the Shell and the rows, capture `leaderboard`, `[Analytics] screen
  Leaderboard`, closes) and `tests/e2e/notifications.luau` (three `/notify` sent together, shown in turn and measured against the real
  `TouchGui` Jump button and thumbstick frame, the Hud keys and the counter, capture `toasts`).
- Live only: the cross-server board on a published test universe, real-device touch controls.
