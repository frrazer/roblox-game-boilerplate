# 02: Headless service harness and pre-commit check

**What to build:** Services can be loaded and tested without Studio through the harness ported from Steal the Speed, and every commit runs `check` automatically.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] The harness loads a server service with stubbed data and drives it headlessly
- [ ] Daily rewards are tested through the harness: claim, double-claim refused, streak reset after a missed day
- [ ] A pre-commit hook runs `pnpm run check` and blocks a failing commit
- [ ] `pnpm run check` is green
