# 19: Tester checks moving parts, actions and rhythm

**What to build:** The sample stage gains a moving ball and a pickup; the Tester checks they move, carry or affect the player, and emits a rhythm report per stage.

**Blocked by:** 18 (Tester that plays a stage)

**Status:** built — owner/Studio steps pending

- [ ] A frozen moving part makes the run fail
- [ ] A pickup with no effect makes the run fail
- [ ] The rhythm report gives time at slow and fast speed, hard and rest beats, and alerts for 20 s without novelty or two hard beats without a checkpoint
- [ ] Thresholds live in config, not in code
