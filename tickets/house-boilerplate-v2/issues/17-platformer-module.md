# 17: Platformer genre module with a sample stage

**What to build:** A separate, omittable platformer module provides stages, death, respawn at the start of the current stage and checkpoints; a sample stage is built from level data with generated Plans and an offline reachability proof.

**Blocked by:** 02 (Headless service harness and pre-commit check)

**Status:** built — T2 pending (Studio)

- [ ] The core game runs with the module removed
- [ ] Respawn returns the player to the start of the current stage (headless-tested)
- [ ] Plans (overview, top, side, with jump distances) are generated from the sample stage's level data
- [ ] The offline check proves every jump reachable and fails on an impossible one
