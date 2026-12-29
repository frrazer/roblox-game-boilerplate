# 09: Analytics reporting module

**What to build:** One reporting module sends session start and end, screen opened and departure point to Roblox's built-in analytics; a Studio scenario proves the events fire in play.

**Blocked by:** 03 (Studio scenario runner with a boot-to-menu scenario)

**Status:** built — T2 pending (Studio)

- [ ] All game code reports through the one module, never the analytics service directly
- [ ] Event shaping is covered by a headless test
- [ ] A scenario observes session start, a screen opened and session end being reported
- [ ] No third-party provider or HTTP call is added
