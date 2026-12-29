---
name: roblox-build-orchestrator
description: Coordinate an explicitly requested parallel Roblox build or multi-agent asset pipeline within the house starter, including the level pipeline, owner validation rounds, spot tests and the release checklist.
---

# roblox-build-orchestrator

Read [house integration rules](../../../docs/skills.md) first.

Read docs/skills.md and docs/architecture.md. Use the existing T3 orchestration capabilities when running in T3; inspect the live provider catalog and honor requested model/options. Claude role definitions are in .claude/agents; Codex can read those briefs but they are not native Codex agent configuration.

Give each worker a bounded objective, exact output paths, permitted tools, acceptance checks and unresolved dependencies. Allocate disjoint file paths in the one shared checkout: no worktree per worker (AGENTS.md, One checkout). Asset workers produce files and manifests, not live Studio writes. The parent is the only Studio integrator and preserves the starter architecture.

Validate outputs before integration: licence/provenance, scale, source reproducibility and required local checks. Integrate in small batches, run pnpm run check and Studio playtests. Capture remaining work explicitly; do not convert a missing provider or failed check into fabricated success.

## Owner approvals go through validation rounds

You are the one who publishes rounds and reads answers back (`docs/validation.md`). A chat message is never owner approval.

- **Levels**: drive every level Ticket through `docs/level-pipeline.md` in order: fiche, Plans (OK shape, round `plans-<level>-<date>`), Greybox (Tester, then the owner on a phone; OK fun, `greybox-<level>-<date>`), Concept board by Astra (OK look, `concept-<level>-<date>`), asset split (one Brief per element, each naming its CC0 base and the Greybox box it dresses), final captures from the Plan angles next to the Concept (OK final, `final-<level>-<date>`), Locked. Do not start a step before the previous round is approved. Distances come from level data only; a Concept is never measured.
- **3D and animation**: brief every model and clip from a CC0 base (Kenney, Quaternius; ADR 0001). Astra is briefed for Concepts only, never for a final model. Workers' manifests carry each base's source and licence for `assets/catalog.json` / `THIRD_PARTY.md`.
- **Spot tests**: when a worker or Tester reports `owner test needed:` or something a bot cannot judge, add a text card to the next owner round (`docs/release.md`, Owner spot tests): the place, what to try, the yes/no.
- **Release**: before a prod release, publish test (owner authorization), send the phone link and the `release-<date>-v<version>` checklist round (`pnpm run validation:round release-page`). `pnpm run publish prod --confirm-prod` refuses until that round's five points are yes.

`agents/` and `references/` here are upstream copies; the house worker definitions are `.claude/agents`.

For long runs, scripts/run_log.py can record stages and interventions; inspect --help before use. Upstream references/stage-briefs.md and references/write-boundary.md provide briefing patterns, subject to the local rules. Publication and paid generation are separately authorized actions.
