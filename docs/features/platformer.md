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
| Server: stages, death, respawn | `src/server/Services/PlatformerService/init.luau` |
| Server: Greybox builder | `src/server/Services/PlatformerService/Greybox.luau` |
| Client: current-pad outline | `src/client/Controllers/PlatformerController.luau` |
| Offline check and Plans | `tools/platformer/prove.luau`, `tools/platformer/Plans.luau`, `tools/platformer/cli.mjs` |
| Tests | `tests/platformer.luau` (rules, check, Plans, CLI), `tests/platformer-service.luau` (headless service via `tests/lib/harness.luau`), `tests/platformer-fixture-impossible.luau` |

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
```

- The command prints every step: its edge-to-edge gap, its rise, the longest gap the character covers at that rise, and a verdict. It writes `overview.svg`, `top.svg` and `side.svg` into the output folder.
- Verdicts: `WALK` (no gap, rise of 2 studs or less), `JUMP` (within `Comfort`, 85% of the maximum), `TIGHT` (reachable but beyond the comfort margin, which prints a warning), `IMPOSSIBLE` (the command exits 1).
- A platform narrower than `MinStand` (4 studs) or an empty stage also fails.
- The character profile is stock Roblox: gravity 196.2, JumpPower 50 and WalkSpeed 16. That gives a 6.37-stud apex and an 8.15-stud flat jump. `PlatformerService` applies `JumpPower` to every character, so the proof matches the game. If a game changes gravity or jump, change `Config.Movement` too.
- Overview: a three-quarter view of every box, the route and the stage starts, with a summary that names the tightest jump.
- Top: a true-scale plan on a 4-stud grid, with each jump's gap and rise.
- Side: the route unrolled at true scale, with each jump's real trajectory and its landing point, so the margin past the landing edge is visible.
- Not modelled: ceilings and mid-air obstacles, moving platforms, items that raise speed (the check proves the base speed, which is the worst case). The Greybox playtest covers those.

## Removing it

Delete `src/shared/Platformer`, `src/server/Services/PlatformerService`, `src/client/Controllers/PlatformerController.luau`, `tools/platformer`, `tests/platformer*.luau`, the two `./platformer` lines in `tests/run.luau`, the `level:prove` and `platformer:removable` scripts in `package.json`, and this page. Both `Registry.luau` files register the module only if its folder exists, so they need no edit.

`pnpm run platformer:removable` proves this: it copies the repository to a temporary folder, deletes the module there, and runs the full `check` (format, strict type check, tests, Rojo build).

## Studio test (T2, pending)

1. Play. Walk to the +Z edge of the baseplate and step on the green pad: you get the "Stage 1 of 3" toast and the pad is outlined.
2. Jump to the stage 2 pad, then fall off: you respawn above the stage 2 pad.
3. Touch the red strip: you die and respawn at stage 2.
4. Finish stage 3: you get "Course complete!".

Live only: nothing.
