# Brief template

A Ticket is the owner's one-sentence need, from the player's point of view (`GLOSSARY.md`). The orchestrator turns it into a spec, work slices under `tickets/`, then one Brief per worker using this template, every field filled. A field left vague makes the worker stop and ask.

Standing rules for every worker: write generated and temporary files in one go (overwrite, never `>>` in a loop or a script that copies itself), keep logs under 10 MB, and delete temporary files at the end of each step (an unbounded scratch file can fill the disk). Fan out production of a visual direction (UI look, pet style, environment kit) only after the owner has approved one reference of it.

```
TICKET      <the owner's sentence, verbatim>
GOAL        <one sentence a reviewer can observe as true or false>
BASE        <integration branch> @ <SHA>
OWN         <globs the worker may edit; each one a worker path in docs/owners.md>
DO NOT TOUCH <shared or neighbouring paths; request changes from the integrator instead>
READ FIRST  <at most 3 paths>
SKILL       <one skill from the AGENTS.md routing table, or none>
TIER        <T0|T1|T2>; proof: <exact commands, e.g. pnpm run check; MCP playtest steps from docs/testing.md>
ACCEPTANCE  <2-5 checkable statements; visual work: approved reference image path + yes/no checklist>
BUDGET      <attempts per check: 2 unless stated; capture->edit rounds: 2; asset rebuilds: N>
STOP WHEN   <budget spent, rule conflict, missing seat/login/owner action, a path outside OWN needed>
REPORT      changed files; checks run with the last lines of output; pending for integrator/owner
            (T2 steps or ids, baselines, shared-file requests); anything unverified (live, device, look)
```

A Tester brief gets only TICKET, the build to play, ACCEPTANCE and REPORT: never the builder's report or code.

## Worked example

Ticket: "Players should see their coins go up when they claim the daily reward."

1. Skill: the Ticket changes a reward grant (server data) and its effect is visible on screen, so the routing row is "Gameplay, service, data" → `roblox-code`. A pure counter or window redraw with no rule change would be the UI row → `roblox-ui`.
2. Tier: coins appearing on screen is visible in the engine → T2 (the `roblox-code` row stops at T2 when visible). The streak and amount rules alone would be T1.
3. Paths from `docs/owners.md`: `src/server/Services/DailyRewardService.luau`, `src/shared/Utils/DailyReward.luau`, `tests/<suite>.luau` are worker paths; `src/shared/Packets.luau` and `src/server/Data/PlayerData.luau` are integrator-only.

```
TICKET      Players should see their coins go up when they claim the daily reward.
GOAL        Claiming today's daily reward raises the Hud coin counter by that day's amount.
BASE        <integration branch> @ <SHA>
OWN         src/server/Services/DailyRewardService.luau, src/shared/Utils/DailyReward.luau, tests/<suite>.luau
DO NOT TOUCH src/shared/Packets.luau, src/server/Data/PlayerData.luau, src/client/Controllers/UIController/**
READ FIRST  docs/architecture.md, docs/features.md (Daily reward), docs/testing.md
SKILL       roblox-code
TIER        T2; proof: pnpm run check; MCP playtest per docs/testing.md step 3 (claim, counter rises)
            (pnpm run studio:test --only <id> once ticket 03 lands)
ACCEPTANCE  a Lune test claims day 1 and asserts Cash rises by GameConfig.DailyRewards[1];
            a second claim the same day is refused; Hud capture after the claim shows the new total
BUDGET      2 attempts per check; 2 capture->edit rounds
STOP WHEN   the fix needs a packet or saved-key change: report the request, do not edit those files
REPORT      as the template
```
