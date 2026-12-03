# Platformer (genre module)

An omittable obby module: a course of stages built from level data, death, respawn at the start of the current stage, and checkpoints. The core game does not depend on it.

## What the player sees

- Off the +Z edge of the baseplate, a grey course: green pads start each stage, the gold pad is the finish, red strips are hazards.
- Stepping on a stage's green pad starts that stage ("Stage 2 of 3" toast). Stages advance one at a time; an earlier pad changes nothing and a pad cannot be skipped.
- Falling below `KillY` or touching a hazard kills. The next character appears above the start pad of the current stage. Before the first pad, Roblox's normal spawn is used.
- The current stage's pad is outlined (client `Highlight`). Reaching the finish from the last stage shows "Course complete!".

## Files

| Part | File |
| --- | --- |
| Config (character profile, comfort margin, `KillY`, respawn height) | `src/shared/Platformer/Config.luau` |
| Level data (the single source) | `src/shared/Platformer/Levels/Sample.luau` |
| Stage rules (pure) | `src/shared/Platformer/Stages.luau` |
| Jump check (pure) | `src/shared/Platformer/Reach.luau` |
| Tester route and verdict (pure) | `src/shared/Platformer/Route.luau` |
| Server: stages, death, respawn | `src/server/Services/PlatformerService/init.luau` |
| Server: Greybox builder | `src/server/Services/PlatformerService/Greybox.luau` |
| Client: current-pad outline | `src/client/Controllers/PlatformerController.luau` |
| Offline check and Plans | `tools/platformer/prove.luau`, `tools/platformer/Plans.luau`, `tools/platformer/cli.mjs` |
| Tester driver (Studio) | `tests/e2e/_harness.luau` (`H.playCourse`, `H.testerRun`, `H.setTesterSpeed`, `H.moveCoursePlatform`), `tests/e2e/stage-play-slow.luau`, `stage-play-fast.luau`, `stage-play-out-of-reach.luau` |
| Tests | `tests/platformer.luau` (rules, check, Plans, CLI), `tests/platformer-service.luau` (headless service via `tests/lib/harness.luau`), `tests/platformer-fixture-impossible.luau`, `tests/platformer-tester.luau` (route, verdicts, out-of-reach fixture, inputs-only guard) |

State: the stage lasts for the session only. It is the `PlatformerStage` player attribute (0 = not started), and `PlatformerFinished` is set at the finish. No `PlayerData` field and no packet: every touch is resolved on the server. Each new stage is reported to analytics with `TelemetryService:StageReached(player, stage, levelName)` ([analytics.md](analytics.md)); the dependency runs platformer to core only.

## Level data

A level is a pure Luau table, with no requires, so Lune can load it:

```lua
return {
	Name = "Sample",
	Stages = {
		{
			Platforms = { { Name = "Stage1Start", Position = { 0, -0.5, 70 }, Size = { 12, 1, 12 } }, ... },
			Hazards = { { Name = "HazardStrip", Position = { -3, 7.1, 154 }, Size = { 6, 0.2, 8 } } }, -- optional
		},
	},
}
```

- `Position` is a box's centre and `Size` its extents, in studs, axis-aligned.
- The route is the platforms in order, stage after stage. A stage's first platform is its checkpoint (start pad). The last platform of the last stage is the finish.
- Hazards kill on touch, do not collide and are not on the route.
- To use another level, point the `Level` require in `PlatformerService/init.luau` at it and pass its path to `level:prove`.

## Plans and the offline check

```sh
pnpm run level:prove                                   # Sample into build/plans/Sample/
pnpm run level:prove <level.luau> <out-dir>
pnpm run level:prove <level.luau> <out-dir> --move Step3=-20,0,0   # with one platform moved (exits 1 when out of reach)
```

- The command prints every step: its edge-to-edge gap, its rise, the longest gap the character covers at that rise, and a verdict. It writes `overview.svg`, `top.svg` and `side.svg` into the output folder.
- Verdicts: `WALK` (no gap, rise of 2 studs or less), `JUMP` (within `Comfort`, 85% of the maximum), `TIGHT` (reachable but beyond the comfort margin, which prints a warning), `IMPOSSIBLE` (the command exits 1).
- A platform narrower than `MinStand` (4 studs) or an empty stage also fails.
- The character profile is stock Roblox: gravity 196.2, JumpPower 50 and WalkSpeed 16. That gives a 6.37-stud apex and an 8.15-stud flat jump. `PlatformerService` applies `JumpPower` to every character, so the proof matches the game. If a game changes gravity or jump, change `Config.Movement` too.
- Overview: a three-quarter view of every box, the route and the stage starts, with a summary that names the tightest jump.
- Top: a true-scale plan on a 4-stud grid, with each jump's gap and rise.
- Side: the route unrolled at true scale, with each jump's real trajectory and its landing point, so the margin past the landing edge is visible.
- Not modelled: ceilings and mid-air obstacles, moving platforms, items that raise speed (the check proves the base speed, which is the worst case). The Greybox playtest covers those.

## Tester: playing the course

The Tester (`GLOSSARY.md`) plays the sample course in Studio the way a player does and accepts or refuses each stage.

- Route: `Route.Plan` turns the level data and a jump report at the Tester's speed into legs: walk from the spawn to the first start pad, then for each step a run-up point on the takeoff platform and an aim point on the landing one (the centre, or the point farthest from a hazard, at least `HazardClearance` studs away). The leg into a start pad belongs to the stage before it.
- Inputs only: `H.playCourse` writes `Humanoid:Move` (a partly pushed stick near a target) and `Humanoid.Jump` (at the takeoff edge) in a render step after the PlayerModule's. It never places, pushes or sends the character anywhere, never writes a stage attribute or calls a chat command. `tests/platformer-tester.luau` fails `check` if the driver section or a `stage-play-*` scenario names a pivot, CFrame, MoveTo, teleport, velocity, position, health or stage write.
- Speeds (`Config.Tester.Speeds`): Slow 16, the base walk speed; Fast 24, the SpeedBoots speed. The Server step sets `Humanoid.WalkSpeed`, the property `InventoryService` sets for the boots.
- Refusals: a missed checkpoint (on the next start pad but `PlatformerStage` did not advance, or the finish without `PlatformerFinished`), stuck (no `Progress` studs closer for `StuckSeconds`), a missed jump (landed back `JumpAttempts` times), off route (landed on no route platform), timeout (`StageSeconds`), and an undesigned death: any death no hazard caused, a fall below `KillY` included. A hazard death is designed: the Tester waits for the respawn at the stage start and replays the stage, `HazardRetries` times at most.
- Report: the step value, or the step error on a refusal, lists `Stage N PASS|FAIL|NOT REACHED at speed S: <reason>` per stage, then `owner test needed: ...` lines.
- Owner test needed: what the Tester does not play. Hazards (it steers clear of them, so that touching one kills and respawns at the stage start stays an owner test), `Tight` jumps at the tested speed (they need a precise takeoff), and any platform field other than `Name`, `Position` and `Size` (a moving or timed part).
- Out of reach: `Config.Tester.OutOfReach` moves `Step3` by (-20, 0, 0), beyond the fast jump too. Headless, `Route.Moved` plus `Reach.Check` and `Route.Judge` refuse stage 1 at both speeds, and `level:prove --move Step3=-20,0,0` exits 1 (both in `tests/platformer-tester.luau`). Live, `stage-play-out-of-reach` moves that Greybox part, the Tester still follows the designed route, and the scenario passes only when the Tester refuses a stage naming `Step3`; its last step puts the part back.

```sh
pnpm run studio:test --only stage-play-slow,stage-play-fast,stage-play-out-of-reach
```

The three scenarios each start a fresh Play and take about a minute; they are not core scenarios.

## Removing it

Delete `src/shared/Platformer`, `src/server/Services/PlatformerService`, `src/client/Controllers/PlatformerController.luau`, `tools/platformer`, `tests/platformer*.luau`, `tests/e2e/stage-play-*.luau`, the `./platformer` lines in `tests/run.luau`, the two Platformer sections at the end of `tests/e2e/_harness.luau`, the `level:prove` and `platformer:removable` scripts in `package.json`, and this page. Both `Registry.luau` files register the module only if its folder exists, so they need no edit.

`pnpm run platformer:removable` proves this: it copies the repository to a temporary folder, deletes the module there, and runs the full `check` (format, strict type check, tests, Rojo build).

## Studio test (T2, pending)

1. Play. Walk to the +Z edge of the baseplate and step on the green pad: you get the "Stage 1 of 3" toast and the pad is outlined.
2. Jump to the stage 2 pad, then fall off: you respawn above the stage 2 pad.
3. Touch the red strip: you die and respawn at stage 2.
4. Finish stage 3: you get "Course complete!".
5. Owner tests the Tester flags: touch the red strip on stage 2 (dies, respawns at stage 2).

Live only: nothing.
