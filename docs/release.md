# Environments and release

| Environment | Where | Data |
| --- | --- | --- |
| dev | `build/starter.rbxlx` opened in Studio, unpublished | Mock DataStore, reset on every Play |
| test | A separate Roblox experience you own | Real DataStores, safe to wipe |
| prod | The public experience | Real players. Never test persistence or purchases here |

Create the test and prod experiences by hand on the Creator Dashboard (the API cannot create them). Put their ids in `places.json`. Ids are not secrets.

## Publishing

```sh
export ROBLOX_API_KEY=...   # Open Cloud key: universe-places, Write, on both experiences
pnpm run publish test
pnpm run publish prod --confirm-prod
```

The command builds, then uploads `build/starter.rbxlx` as a new published version through Open Cloud. It refuses, before any build or network call, without `--confirm-prod` for prod, while the owner's release checklist is not all yes (prod only, below), without ids, or without a key. Agents run it only when the user explicitly asks for that environment in the current conversation. A build contains only file-backed content; see docs/assets.md before publishing.

Enable Studio access to API services on the test experience to test saving from Studio. Studio sessions use a separate DataStore (`PlayerData_Studio`, see `DataService`), so data saved from Studio never appears on live servers and the reverse; validate live persistence on the published test experience. Products and game passes have different ids per experience; set the ids for the experience you publish to in `src/shared/Features/Robux/Monetization.luau` before each publish.

## Opening the test build on a phone

The owner plays the test experience in the normal Roblox app, signed in with the account that owns it (or a collaborator the owner added). Team Test and the Device Simulator run inside Studio on a computer; they are not a real phone.

1. The orchestrator gets the owner's yes to publish test, then runs `pnpm run publish test`. It prints the version number.
2. Keep the test experience **Private** (Creator Dashboard > the test experience > Configure > Privacy). Its owner and collaborators can still join; nobody else can.
3. If an older version still runs, shut its servers so the phone joins the new one: Creator Dashboard > the test experience > the place's menu > Restart servers (or, on the experience page, the menu > Shut Down All Servers).
4. The orchestrator sends the owner the link `https://www.roblox.com/games/<test placeId>` (from `places.json`). On the phone it opens the Roblox app; tap Play.

Private servers are not needed for this and cost Robux on most experiences; do not use them for owner tests.

## Release checklist (owner, real phone)

Before each prod release the owner plays the test build for 10 minutes on a real phone, then answers five yes/no points on a validation page. Prod publishing is blocked until all five are yes.

| Id | Point (as the owner reads it) |
| --- | --- |
| `opens` | The test game opens on the phone to the menu in under 20 seconds, with no black screen or error message |
| `touch` | Every button and the joystick respond on the first tap; nothing sits under the notch or the touch controls |
| `loop` | Ten minutes of play (game, shop, rewards) with no blocker and no moment of not knowing what to do |
| `smooth` | Smooth for the whole ten minutes: no stutter, no unusual phone heating |
| `saved` | After leaving and rejoining, progress (coins, level, test purchases) is still there |

The questions the owner reads are in `tools/validation/release.mjs` (`RELEASE_CHECKLIST`, in the owner's language); the ids are stable because they key the answers.

1. Publish test and send the phone link (above).
2. Build the round. Its id starts with `release-`; put the date and the test version in it:

   ```sh
   pnpm run validation:round release-page --round release-<YYYY-MM-DD>-v<test version>
   ```

3. Publish the page and read the answers back exactly as any round (`docs/validation.md`, steps 2 and 3).
4. `pnpm run validation:round release-status` prints `release checklist: all yes` or why it is blocked (exit 1).

`pnpm run publish prod --confirm-prod` reads the newest `qa/rounds/release-*/` round (by `createdAt`) and its `answers.json`, and refuses unless that round shows all five points and each one is yes. A newer test build needs a new checklist round: a newer release round that is still pending blocks again. Any "Non" goes back to the orchestrator with the owner's comment; fix, publish test, new round.

## Owner spot tests

When the Tester or a scenario cannot judge something (a hazard that must kill, a jump's feel, a touch gesture, a sound on a real phone), the agent asks the owner for a spot test instead of guessing. The agent sends the request to the orchestrator, who adds it to a round; the owner never gets a chat question.

A spot-test card is a text card with three lines, in the owner's language:

- **Où**: the place, findable without a map (world, stage, the named object, what is next to it).
- **Essaie**: one action, as a player does it.
- **Question**: one yes/no question, where yes means "works as intended".

```sh
pnpm run validation:round page --round spot-<topic>-<date> \
  --ask 'spot-hazard-deck:phone:Où : stage 2, le deck rouge après le pont.\nEssaie : touche la bande rouge exprès.\nQuestion : tu meurs et tu réapparais au début du stage 2 ?'
```

- `--ask <screen>:<device>:<text>` makes a card with no image (a literal `\n` is a line break). The screen is the spot id (`spot-<place>`), the device is `phone`. Add `--capture <screen>:phone:<png>` with the same screen to show where it is.
- Several spot tests go in one round; the owner does them in one session on the test build (above).
- A spot is approved when its card is yes. A no goes back to the requesting agent with the comment verbatim.
- Round ids starting with `release-` are refused here; they are the release checklist.

## After release

- Script errors from live servers and clients appear automatically in the Creator Dashboard error report. `ErrorReportService` adds grouped `ScriptError` custom events on top (docs/features.md); do not add a third pipeline.
- Built-in analytics (players, sessions, retention, Robux revenue, devices) need no code: Creator Dashboard > your experience > Analytics.
- Custom analytics come from `TelemetryService` (docs/architecture.md, Analytics): the onboarding funnel, the Shop funnel, the coin economy and custom events, under Analytics > Funnels, Economy and Custom events. They need real players on the published experience; there is a processing delay, so check the next day rather than live.
