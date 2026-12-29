# Level pipeline

Every level Ticket goes through the same steps, in order. A step starts only when the step before it has its owner yes. Terms (Plan, Concept, Greybox, Tester, Locked screen) are in `GLOSSARY.md`. Rounds are owner validation pages (`docs/validation.md`): one round per step, id `<step>-<level>-<date>`, published by the orchestrator, answers read back with `pnpm run validation:round read`.

Two rules hold at every step:

- **Distances come from level data only.** Plans, the Greybox, the Tester's route and the final captures are all generated from `src/shared/Features/Platformer/Levels/<Level>.luau`. A Concept is never measured, scaled or traced for a distance, a size or a position.
- **Concepts only from Astra; models from CC0 bases** (ADR 0001). Astra paints the Concept. Final meshes and animations start from a rigged CC0 base (Kenney, Quaternius) that agents pick, assemble, reshape and recolour. Nothing is sculpted from scratch or produced by text/image-to-3D.

| # | Step | Produced by | Artefact | Owner approval | Round |
| --- | --- | --- | --- | --- | --- |
| 1 | Fiche | Orchestrator | Intent in three lines, rhythm per stage, in the level's Ticket file | Shown as the `fiche` card of the Plans round | `plans-<level>-<date>` |
| 2 | Plans | Map worker (roblox-map), level data | `build/plans/<Level>/{overview,top,side}.svg` from `pnpm run level:prove`, exit 0 | **OK shape**: the `<Level>` screen approved (fiche + three views all yes) | `plans-<level>-<date>` |
| 3 | Greybox | Map worker builds; a Tester (never the builder) plays; the owner plays on a phone | The Greybox in Studio, the Tester report, then the owner's spot tests on the test build | **OK fun**: every card of the Greybox round yes | `greybox-<level>-<date>` |
| 4 | Concept board | Astra | One board: mood, signs, props, colours, painted over a Greybox capture | **OK look**: the `<Level>-concept` screen approved | `concept-<level>-<date>` |
| 5 | Asset split | Orchestrator | Asset list in the Ticket: one Brief per asset, each naming the CC0 base and the Greybox box it replaces (size from level data) | None: the approved Concept is the authority | none |
| 6 | Final captures | Integrator (Studio seat) | Captures from the three Plan angles on the dressed level, next to the approved Concept | **OK final**: the `<Level>` screen approved (every view yes) | `final-<level>-<date>` |
| 7 | Locked | Integrator | The approved final captures become the level's reference captures under `qa/` | The final round's yes is the lock | none (reopens only on an owner Ticket) |

A "Non" sends the step back to its producer with the owner's comment verbatim; a fixed step needs a new round (new id), because approval is tied to the sha256 of what was shown.

## 1. Fiche

Three lines of intent (what the player learns or feels, stage by stage), then the rhythm (calm, danger, climb, precision, reward), then the proof line copied from `level:prove` (jump count, the speed proven, any `TIGHT`, the longest gap). It is written in the owner's language and is the first card of the Plans round, so the owner approves intent and shape together.

## 2. Plans

```sh
pnpm run level:prove src/shared/Features/Platformer/Levels/<Level>.luau build/plans/<Level>
pnpm run validation:round page --round plans-<level>-<date> \
  --ask '<Level>:fiche:<fiche text, \n between lines>' \
  --capture <Level>:overview:build/plans/<Level>/overview.svg \
  --capture <Level>:top:build/plans/<Level>/top.svg \
  --capture <Level>:side:build/plans/<Level>/side.svg
```

- `level:prove` must exit 0: no `IMPOSSIBLE` jump and no platform under `MinStand`. A `TIGHT` jump is allowed only if the fiche names it as intended. The round shows the SVGs as they are (no conversion), so the owner judges exactly what the level data draws.
- Never draw, edit or annotate a Plan by hand. To change the shape, change the level data and rerun.

## 3. Greybox

1. The map worker points `PlatformerService` at the level and keeps `level:prove` green (T1). The Greybox is built from the same data at runtime.
2. A Tester (a separate agent with only the Ticket and the game, `docs/brief-template.md`) runs `pnpm run studio:test --only stage-play-slow,stage-play-fast` and reports `Stage N PASS|FAIL` and the `owner test needed:` lines. Any FAIL goes back to the builder before the owner sees anything.
3. The orchestrator asks for owner authorization to publish the test build (`docs/release.md`), then builds the Greybox round from text cards: one `fun` card ("Tu t'es amusé sur ce niveau ?") and one spot-test card per `owner test needed:` line, written as in `docs/release.md` (Owner spot tests). Greybox captures may be added as `--capture` cards for context.

**OK fun** is every card of that round yes. No art is made before it.

## 4. Concept board

Astra paints one board for the level from a Greybox capture (the overview angle) and the fiche: mood, signs, props, colours. It sets the look, nothing else. The board is saved under `assets/source/levels/<Level>/concept.png` with its prompt, and shown in its own round:

```sh
pnpm run validation:round page --round concept-<level>-<date> --capture <Level>-concept:concept:assets/source/levels/<Level>/concept.png
```

## 5. Asset split

The orchestrator lists every element the Concept shows (kit modules, props, signs, VFX, sounds) and writes one Brief per element (or per family) with the skill from `AGENTS.md`: `roblox-3d-model` from a CC0 base, `roblox-texture-gen`, `roblox-vfx`, `roblox-sfx`, `roblox-map` for placement. Each Brief names the Greybox box it dresses, by platform name, with the size read from the level data. Collision stays the level-data box; meshes are dressing.

## 6. Final captures

The dressed level is captured from the three Plan angles, so the owner compares like with like: overview at the Plans' three-quarter angle (yaw 20 degrees, pitch 35 degrees from the -X -Z side), top straight down with the longer axis left to right, side level and perpendicular to the route. The angles live in one place, `Config.Plans` (`src/shared/Features/Platformer/Config.luau`), read by both `tools/platformer/Plans.luau` and the scenario's camera (`H.planCamera` in `tests/e2e/_harness.luau`). The integrator runs the `level-final` scenario on the Studio seat; it hides the GUI, fits each view to the built course and saves `level-overview`, `level-top` and `level-side` into the run. The round puts the approved Concept first, then the three captures:

```sh
pnpm run studio:test --only level-final
pnpm run validation:round page --round final-<level>-<date> \
  --capture <Level>:concept:assets/source/levels/<Level>/concept.png \
  --capture <Level>:overview:<capture> --capture <Level>:top:<capture> --capture <Level>:side:<capture>
```

A yes on a view means "this matches the Concept I approved". Phone captures of the play view (`--@ devices all`) can be added as their own screen.

## 7. Locked

When the final round approves `<Level>`, the integrator copies its captures into the level's reference captures under `qa/` (`docs/owners.md`). From then on the level data, its Plans and its look change only on an owner Ticket that reopens the level; that Ticket restarts the pipeline at the first step it changes.

## Dry run: the sample stage (2026-12-03)

The sample course (`src/shared/Features/Platformer/Levels/Sample.luau` as of commit `11dd176`) through the pipeline, artefact by artefact. Any later change to that level data makes these Plans stale: rerun `level:prove` and open a new Plans round.

Fiche (as shown on the `fiche` card, in the owner's language):

> Intention : apprendre le saut en montant au-dessus du vide (stage 1), éviter un seul danger rouge sur un large pont (stage 2), finir sur des piliers étroits qui demandent de la précision (stage 3).
> Rythme : montée facile, puis pont calme, bande rouge, deux marches, puis piliers en zigzag, puis arrivée dorée.
> Preuve : 15 sauts, tous faisables à la vitesse de base 16, aucun saut serré ; le plus long fait 5 studs (pont vers deck rouge).

| # | Artefact | Command | State |
| --- | --- | --- | --- |
| 1 | Fiche | above | Produced |
| 2 | `build/plans/Sample/overview.svg`, `top.svg`, `side.svg` | `pnpm run level:prove` | Produced: 3 stages, 15 steps, all `JUMP`, no `TIGHT`, "OK every jump is reachable", exit 0 |
| 2 | `qa/rounds/plans-sample-2026-12-03/round.json` (4 cards: fiche, overview, top, side) and `page.html` (gitignored, 0.07 MiB) | `pnpm run validation:round page --round plans-sample-2026-12-03 --ask ... --capture ...` | Produced. Pending: the orchestrator publishes it; the owner answers (OK shape) |
| 3 | `qa/runs/<run>/report.json`; expected: `Stage 1-3 PASS` at speed 16 and at 24 (stage 2's reason: `HazardStrip touched: killed, respawned at the stage start`), plus one `owner test needed: stage 1: Ball kills on touch ...` line | `pnpm run studio:test --only stage-play-slow,stage-play-fast` by a Tester | Not run: pending the Studio seat (the owner's open, logged-in Studio) |
| 3 | `greybox-sample-<date>` round: `fun` card and a `spot-hazard-deck` card ("Où : stage 2, le deck rouge après le pont. Essaie : touche la bande rouge exprès. Question : tu meurs et tu réapparais au début du stage 2 ?") | `pnpm run validation:round page --round greybox-sample-<date> --ask ...` | Pending: test build publish (`places.json` ids are null; owner authorization), then the owner's phone session |
| 4 | `assets/source/levels/Sample/concept.png` and `concept-sample-<date>` round | Astra, then `validation:round page` | Pending Astra and OK fun |
| 5 | Asset list in the Sample Ticket (pads, steps, bridge, hazard deck, pillars, finish dressing from CC0 kits) | orchestrator | Pending OK look |
| 6 | Three captures from the Plan angles and the `final-sample-<date>` round | `pnpm run studio:test --only level-final` (`tests/e2e/Platformer/level-final.luau`, angles from `Config.Plans`) | Scenario written, not run live: pending the dressed level and the Studio seat |
| 7 | Reference captures under `qa/` | integrator | Pending OK final |
