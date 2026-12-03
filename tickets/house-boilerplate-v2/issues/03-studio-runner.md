# 03: Studio scenario runner with a boot-to-menu scenario

**What to build:** The Studio scenario runner is ported: it drives the owner's open, logged-in Studio through StudioMCP (never launching Studio), proves Studio runs the files on disk, and runs a first scenario that boots to the main menu and takes a capture.

**Blocked by:** 01 (Agent working rules: tiers, routing, brief template, owners map)

**Status:** built — T2 pending (Studio)

- [ ] The runner never starts a Studio process; it refuses to run when no synced Studio is open
- [ ] A sync proof fails the run when Studio is not running the files on disk
- [ ] A boot-to-menu scenario passes and writes a capture into the run report
- [ ] The seat lock prevents two agents using Studio at once
