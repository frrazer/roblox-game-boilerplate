# 18: Tester that plays a stage

**What to build:** A Tester drives a real character with player inputs along waypoints from the level data through the sample stage, at slow and fast speed, and refuses the stage on any missed checkpoint, stuck character or undesigned death. What it cannot play, it flags for the owner.

**Blocked by:** 03 (Studio scenario runner with a boot-to-menu scenario), 17 (Platformer genre module with a sample stage)

**Status:** built — T2 pending (Studio)

- [ ] No teleport or stage-skip command is used during the run
- [ ] The run passes on the sample stage at both speeds
- [ ] Moving one platform out of reach makes the run fail
- [ ] Unplayable parts appear in the report as 'owner test needed'
