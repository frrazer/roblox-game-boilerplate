# Platformer (genre module)

An omittable obby module: a course of stages built from level data, death, respawn at the start of the current stage, and checkpoints. The core game does not depend on it.

## What the player sees

- Off the +Z edge of the baseplate, a grey course: green pads start each stage, the gold pad is the finish, red strips are hazards.
- Beside stage 1, a red ball rolls back and forth along its path; touching it kills. On the stage 3 pad, a glowing blue cube (JumpBoost) raises the jump for 5 s.
- Stepping on a stage's green pad starts that stage ("Stage 2 of 3" toast). Stages advance one at a time; an earlier pad changes nothing and a pad cannot be skipped.
- Falling below `KillY` or touching a hazard kills. The next character appears above the start pad of the current stage. Before the first pad, Roblox's normal spawn is used.
- The current stage's pad is outlined (client `Highlight`). Reaching the finish from the last stage shows "Course complete!".

## Files

| Part | File |
| --- | --- |
| Config (character profile, comfort margin, `KillY`, respawn height, Tester, `Mover`, `Rhythm` thresholds) | `src/shared/Platformer/Config.luau` |
| Level data (the single source) | `src/shared/Platformer/Levels/Sample.luau` |
| Stage rules (pure) | `src/shared/Platformer/Stages.luau` |
| Jump check (pure) | `src/shared/Platformer/Reach.luau` |
| Tester route and verdict (pure) | `src/shared/Platformer/Route.luau` |
| Moving part position (pure) | `src/shared/Platformer/Motion.luau` |
| Rhythm report (pure) | `src/shared/Platformer/Rhythm.luau` |
| Server: stages, death, respawn, moving parts, pickups | `src/server/Services/PlatformerService/init.luau` |
| Server: Greybox builder | `src/server/Services/PlatformerService/Greybox.luau` |
| Client: current-pad outline | `src/client/Controllers/PlatformerController.luau` |
| Offline check and Plans | `tools/platformer/prove.luau`, `tools/platformer/Plans.luau`, `tools/platformer/cli.mjs` |
| Tester driver (Studio) | `tests/e2e/_harness.luau` (`H.playCourse`, `H.testerRun`, `H.rhythmReport`, `H.setTesterSpeed`, `H.moveCoursePlatform`, `H.freezeCourseMover`, `H.disableCoursePickup`), `tests/e2e/stage-play-slow.luau`, `stage-play-fast.luau`, `stage-play-out-of-reach.luau`, `stage-play-frozen-mover.luau`, `stage-play-no-effect-pickup.luau`; final captures `H.planCamera`, `tests/e2e/level-final.luau` |
| Tests | `tests/platformer.luau` (rules, check, Plans, CLI), `tests/platformer-service.luau` (headless service via `tests/lib/harness.luau`), `tests/platformer-fixture-impossible.luau`, `tests/platformer-tester.luau` (route, verdicts, out-of-reach fixture, inputs-only guard), `tests/platformer-rhythm.luau` (ball, pickup, frozen and no-effect fixtures, live checks, rhythm and alerts) |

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
			Movers = { { Name = "Ball", Size = { 4, 4, 4 }, Path = { { -6, 2.5, 80 }, { -6, 2.5, 100 } }, Speed = 8 } }, -- optional
			Pickups = { { Name = "JumpBoost", On = "Stage3Start", Size = { 3, 3, 3 }, JumpPower = 56, Seconds = 5 } }, -- optional
		},
	},
}
```

- `Position` is a box's centre and `Size` its extents, in studs, axis-aligned.
- The route is the platforms in order, stage after stage. A stage's first platform is its checkpoint (start pad). The last platform of the last stage is the finish.
- Hazards kill on touch, do not collide and are not on the route.
- Movers are balls the server moves back and forth along `Path` (two or more points) at `Speed` studs/s, every Heartbeat. They kill on touch: the server also kills a root within the ball's radius plus `Config.Mover.HitReach`, since anchored parts it moves do not reliably fire `Touched`. They do not collide.
- Pickups sit on top of the platform `On` (of the same stage). Touching one sets the toucher's `Humanoid.JumpPower` to `JumpPower` for `Seconds`, then back to `Config.Movement.JumpPower`; a fresher touch extends it. They do not collide and stay in place.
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
- Moving parts and pickups (`PART` lines): a mover that would not move (`Speed` 0 or no path length) and a pickup with no effect (`JumpPower` not above the base, `Seconds` 0, or `On` not a platform of its stage) fail the command. A mover is modelled conservatively as the box its whole path sweeps, a hazard zone: the Tester's route keeps `HazardClearance` from it, the Plans draw it as a hazard, and being hit stays an owner test. A pickup only raises the jump, so the proof keeps the base jump, the worst case.
- Rhythm: the command prints the rhythm report (below) at both Tester speeds; its alerts only warn.
- Not modelled: ceilings and mid-air obstacles, moving platforms, items that raise speed (the check proves the base speed, which is the worst case). The Greybox playtest covers those.

## Tester: playing the course

The Tester (`GLOSSARY.md`) plays the sample course in Studio the way a player does and accepts or refuses each stage.

- Route: `Route.Plan` turns the level data and a jump report at the Tester's speed into legs: walk from the spawn to the first start pad, then for each step a run-up point on the takeoff platform and an aim point on the landing one (the centre, or the point farthest from a hazard, at least `HazardClearance` studs away). The leg into a start pad belongs to the stage before it.
- Inputs only: `H.playCourse` writes `Humanoid:Move` (a partly pushed stick near a target) and `Humanoid.Jump` (at the takeoff edge) in a render step after the PlayerModule's. It never places, pushes or sends the character anywhere, never writes a stage attribute or calls a chat command. `tests/platformer-tester.luau` fails `check` if the driver section or a `stage-play-*` scenario names a pivot, CFrame, MoveTo, teleport, velocity, position, health or stage write.
- Speeds (`Config.Tester.Speeds`): Slow 16, the base walk speed; Fast 24, the SpeedBoots speed. The Server step sets `Humanoid.WalkSpeed`, the property `InventoryService` sets for the boots.
- Moving parts: while a stage plays (at least `MoverSeconds`), the Tester reads each of its movers' positions every `MoverSample` seconds; one that travelled less than `MoverTravel` studs is a `FrozenMover` refusal.
- Pickups: a pickup is a leg of its own (`Kind = "Pickup"`), walked onto right after landing on its platform, first thing in the stage on a start pad. Standing on it, the humanoid's `JumpPower` must become the pickup's within `PickupSeconds`, or the stage is refused with `NoEffect`.
- Hazard touch (a Probe): a static hazard that lies on a platform of its stage (footprint centre over the top, bottom at the top) is touched once on purpose. Right after landing on that platform the Tester steers onto the hazard's top centre with the stick; it must kill within `HazardTouchSeconds` (else `HarmlessHazard`), the death must be that hazard's (else `UndesignedDeath`), and the character must be alive on the stage's start pad within `RespawnSeconds` (else `NoRespawn`). Then the stage is replayed from its start with a fresh `StageSeconds`, and the pass reason says `<hazard> touched: killed, respawned at the stage start`. A live stage that passes without touching its Probe is refused (`Probe: ... never touched`). The sample's stage 2 `HazardStrip` on `HazardDeck` is its one Probe. This deliberate death does not count against `HazardRetries`.
- Refusals: a missed checkpoint (on the next start pad but `PlatformerStage` did not advance, or the finish without `PlatformerFinished`), stuck (no `Progress` studs closer for `StuckSeconds`), a missed jump (landed back `JumpAttempts` times), off route (landed on no route platform), timeout (`StageSeconds`), and an undesigned death: any death no hazard caused, a fall below `KillY` included. A hazard death is designed: the Tester waits for the respawn at the stage start and replays the stage, `HazardRetries` times at most.
- Report: the step value, or the step error on a refusal, lists `Stage N PASS|FAIL|NOT REACHED at speed S: <reason>` per stage (a pass gives its legs and measured seconds), then `owner test needed: ...` lines; `H.testerRun` adds `rhythm` (the report's lines) and `rhythmAlerts`.
- Owner test needed: what the Tester does not play. Movers (it steers clear of their whole path, so being hit stays an owner test), a hazard that lies on no platform (it cannot walk onto it), `Tight` jumps at the tested speed (they need a precise takeoff), and any platform field other than `Name`, `Position` and `Size` (a moving or timed part).
- Out of reach: `Config.Tester.OutOfReach` moves `Step3` by (-20, 0, 0), beyond the fast jump too. Headless, `Route.Moved` plus `Reach.Check` and `Route.Judge` refuse stage 1 at both speeds, and `level:prove --move Step3=-20,0,0` exits 1 (both in `tests/platformer-tester.luau`). Live, `stage-play-out-of-reach` moves that Greybox part, the Tester still follows the designed route, and the scenario passes only when the Tester refuses a stage naming `Step3`; its last step puts the part back.

- Frozen mover: `stage-play-frozen-mover` swaps `Config.Tester.FrozenMover` (the ball) for a still copy and passes only when the Tester refuses stage 1 with `FrozenMover` naming it. No effect: `stage-play-no-effect-pickup` turns off the touch of `Config.Tester.NoEffectPickup` and passes only on a `NoEffect` refusal naming it. Headless, `Route.Changed` makes the same fixtures in level data (`Speed = 0`, `JumpPower` = base): `Reach.Check` and `Route.Judge` refuse their stage (`tests/platformer-rhythm.luau`). Both scenarios put the part back.

```sh
pnpm run studio:test --only stage-play-slow,stage-play-fast,stage-play-out-of-reach,stage-play-frozen-mover,stage-play-no-effect-pickup
```

The five scenarios each start a fresh Play and take about a minute; they are not core scenarios.

Final captures: `level-final` (`pnpm run studio:test --only level-final`) holds the camera on the built course from the three Plan views (`H.planCamera`: overview at `Config.Plans` yaw 20 and pitch 35 degrees, the same angles as the overview Plan; top; side) with the GUI hidden, and saves `level-overview`, `level-top` and `level-side` for the final round (`docs/level-pipeline.md`, step 6).

## Rhythm report

`Rhythm.Report` times the Tester's route for every stage at both Tester speeds, from level data alone (ground path at the walk speed, plus what a jump's airtime adds), and marks a beat at the end of every leg. `level:prove` prints it; `H.testerRun` returns it next to the measured stage times. Every threshold is in `Config.Rhythm`.

- Hard beat: a tight jump, a gap of at least `HardReach` (70%) of the range at that speed, a landing top of `NarrowArea` (16 studs squared) or less, or a landing within `HazardNear` (2 studs) of a hazard or a mover's path.
- Rest beat: a walk, a checkpoint or the finish, or a landing of `RestArea` (64 studs squared) or more. Every other leg is normal.
- Novelty: a checkpoint, a hard beat, or the first sight of a hazard, mover or pickup.
- Alerts (warnings, not refusals): `NoveltySeconds` (20 s) with no novelty, and `HardBeatsWithoutCheckpoint` (2) hard beats in one stage, checkpoint to checkpoint.
- The sample has no alert: one hard beat per stage (Step1 by the ball, HazardDeck, Pillar1).

## Removing it

`pnpm run feature:remove platformer` deletes `src/shared/Platformer`, `src/server/Services/PlatformerService`, `src/client/Controllers/PlatformerController.luau`, `tools/platformer`, `tests/platformer*.luau`, `tests/e2e/stage-play-*.luau`, `tests/e2e/level-final.luau`, this page, the `./platformer` lines in `tests/run.luau`, the marked `platformer` block in `tests/e2e/_harness.luau` and the `level:prove` and `platformer:removable` scripts (`tools/features/features.json`). Both `Registry.luau` files register the module only if its folder exists, so they need no edit.

`pnpm run platformer:removable` (alias of `pnpm run feature:removable platformer`) proves this: it copies the repository to a temporary folder, removes the module there, checks the core scenarios name nothing removed, and runs the full `check` (format, strict type check, tests, Rojo build).

## Studio test (T2, pending)

1. Play. Walk to the +Z edge of the baseplate and step on the green pad: you get the "Stage 1 of 3" toast and the pad is outlined.
2. Jump to the stage 2 pad, then fall off: you respawn above the stage 2 pad.
3. Touch the red strip: you die and respawn at stage 2 (the Tester proves this too, with real inputs).
4. On the stage 3 pad, walk through the blue cube: you jump higher for 5 s. Finish stage 3: you get "Course complete!".
5. On a new Play, walk into the rolling ball beside stage 1: you die and respawn at stage 1.
6. Owner test the Tester flags: get hit by the ball on stage 1 (dies, respawns at stage 1). The red strip is no longer one: the Tester touches it.

Live only: nothing.
