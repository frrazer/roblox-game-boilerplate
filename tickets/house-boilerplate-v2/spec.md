Status: ready-for-agent

# House boilerplate v2: a finished starter game, real testing, no regressions

## Problem Statement

The owner builds Roblox games entirely through AI agents and cannot read code. Today:

- The boilerplate is a code skeleton. Every new game rebuilds menus, HUD, shop and loop from scratch.
- The best tooling (tiered done-ness, Studio scenario runner, visual baselines, phone captures, gate) only lives in Steal the Speed. The boilerplate has none of it, and the two repos drift.
- Agents test platforms badly. Studio scenarios jump to a stage by command instead of playing it, so broken jumps, dead moving parts and failed actions reach the owner.
- Approved screens keep regressing. The shared Theme changed 67 times in 30 days, art directions were swapped mid-build and baselines were re-recorded over approved ones.
- AI-made 3D models look blocky or mushy and animations move stiffly.
- There is no measurement of retention, session length or where players quit, so nobody knows what to fix to climb the charts.

## Solution

The boilerplate becomes the single source of truth for every house game:

- It ships a complete, tested, genre-neutral starter game, plus a platformer (obby) genre module.
- The owner only writes Tickets (one sentence, player's point of view) and accepts work by playing and viewing captures, answering yes/no.
- Agents work in a fixed pipeline. For levels, every Ticket passes three owner approvals: Plans (shape), Greybox (fun) and Concept (look). A Tester that is never the builder checks each part as a player would, and the owner tests what a bot cannot play.
- Approved screens become Locked screens and the Theme is frozen; only an owner Ticket reopens either.
- Phone comes first. The owner receives real in-game captures on phone, small Android, tablet and PC, and plays a test build on a real phone before each release.
- Every 3D model and animation starts from a rigged CC0 base that agents only modify (ADR 0001). Astra paints Concepts only.
- The game reports the funnel and retention signals to Roblox's built-in analytics from day one.
- Once the boilerplate is ready, Steal the Speed is moved onto it, launched, and the next game is chosen from trends and real numbers.

## User Stories

### Owner workflow

1. As the owner, I want to write a Ticket as a single player-side sentence, so that I never have to describe how to build it.
2. As the owner, I want agents to turn my Ticket into a spec, then into work slices, then into Briefs, so that the work is split without me.
3. As the owner, I want every question asked of me to be a yes/no question with a recommendation, so that I can decide in a word.
4. As the owner, I want each Ticket file to show what it is, why (which metric it should move), what I will see to accept it, and its status, so that I always know where things stand.
5. As the owner, I want to accept or reject every capture on a single private web page with a yes/no and a comment per image, readable from my phone, so that no feedback is lost in chat.
6. As the owner, I want agents to read my answers from that page directly, so that I never copy-paste.
7. As the owner, I want to be asked to test a specific spot on a test build when a bot cannot judge it, so that hard-to-automate checks still happen.
8. As the owner, I want a short checklist and one 10-minute session on my real phone before each release, so that touch feel and performance are verified on real hardware.
9. As the owner, I never want to read code or diagnose a failure, so that my role stays producer.

### Starter game

10. As the owner, I want a new game created from the boilerplate to already have a loading screen and main menu, so that it looks finished from minute one.
11. As the owner, I want a phone-first HUD in the starter game, so that players see their progress clearly on small screens.
12. As a player, I want settings for music, sound effects and graphics, so that I can tune the game to my device.
13. As a player, I want a shop with Robux developer products and game passes, so that I can support the game and get rewards.
14. As a player, I want daily rewards and quests, so that I have a reason to come back every day.
15. As a player, I want a leaderboard, so that I can compare myself to others.
16. As a player, I want a pet inventory, so that I can collect, equip and show off pets.
17. As a new player, I want a short tutorial, so that I understand the loop in my first minute.
18. As a player, I want my progress saved reliably, so that I never lose it.
19. As the owner, I want genre-specific parts (stages, death, respawn, bosses) to live in a separate platformer module, so that the core stays reusable for other genres.
20. As the owner, I want to delete an unused starter feature with a documented list of its files, so that a game carries no dead content.

### Measurement

21. As the owner, I want every game to report session start and end, so that I know session length.
22. As the owner, I want every stage reached, screen opened, purchase made and player departure reported with where it happened, so that I know where and when players quit.
23. As the owner, I want day-1 and day-7 retention visible in the Creator Hub, so that I can judge if the game can climb the charts.
24. As the owner, I want the stage where players drop off most to be reopened first, so that fixes target real problems.
25. As the owner, I want the analytics code to sit behind one reporting module, so that a second provider can be added later without rewriting callers.

### Testing and anti-regression

26. As the owner, I want a Tester agent, never the builder, to check each specific part (one stage, one screen, one monster), so that nobody grades their own work.
27. As the owner, I want the Tester to receive only the Ticket and the game, not the builder's explanation, so that it is not biased.
28. As the owner, I want the Tester to drive a real character with player inputs (move, jump, use) along a route taken from the level data, so that it plays instead of teleporting.
29. As the owner, I want each stage checked at slow and fast speed, so that "faster means farther" holds and no section breaks at one speed.
30. As the owner, I want moving parts (balls, platforms) checked to really move and carry the player, so that dead mechanisms are caught.
31. As the owner, I want every action (collect, activate, steal a pet, buy) checked to produce its effect, so that broken interactions are caught.
32. As the owner, I want a stage refused if the character gets stuck or dies without a designed reason, so that unfair spots never ship.
33. As the owner, I want the Tester to fall back to checking that everything looks right when a part cannot be played by a bot, and flag it for me, so that nothing is silently skipped.
34. As the owner, I want a rhythm report per stage (time at slow and fast speed, hard and rest beats, alerts for long dull stretches or two hard beats without a checkpoint), so that I can judge fun with data.
35. As the owner, I want every approved screen to become a Locked screen whose reference captures no agent can change, so that approved UI stops regressing.
36. As the owner, I want any pixel change on a Locked screen to block integration unless my Ticket reopens that screen, so that regressions are caught automatically.
37. As the owner, I want one frozen Theme file for colours, fonts and sizes, so that the look is consistent and only changes on my Ticket.
38. As the owner, I want a Theme change to reopen every Locked screen for re-approval, so that I see the full impact of a style change.
39. As the owner, I want every screen captured in-game on a recent iPhone (notch and touch controls visible), a small Android, a tablet and a PC, so that I validate what players really see.
40. As the owner, I want a screen refused if it fails on any one format (thumb-size buttons, nothing under the notch or touch controls), so that phone players are never second-class.
41. As the owner, I want everything living (pets, monsters, pickups, characters) to have at least an idle motion and a reaction, checked on a close-up, so that the world never feels unfinished.
42. As the owner, I want the full scenario suite and the gate run before each integration batch, so that regressions are caught before they reach me.

### Level pipeline

43. As the owner, I want each level to start from a short fiche (intent in three lines, rhythm), so that its purpose is clear before any building.
44. As the owner, I want Plans (overview, top and side view with measured jump distances) generated from the level's real data, so that I approve the shape with exact information.
45. As the owner, I want every jump in the Plans proven reachable before the Greybox is built, so that impossible layouts are caught on paper.
46. As the owner, I want a playable Greybox checked by the Tester and played by me on my phone, so that I approve fun before any art is made.
47. As the owner, I want an Astra Concept board (mood, signs, props, colours) approved after the Greybox, so that art is only made for fun levels.
48. As the owner, I want the approved Concept turned into an asset list split across agents, so that art production runs in parallel.
49. As the owner, I want final captures taken from the same angles as the Plans, compared to the Concept and then locked, so that the finished level matches what I approved.

### 3D and animation

50. As the owner, I want every model and animation to start from a rigged CC0 base (e.g. Kenney, Quaternius) that agents only pick, assemble, reshape and recolour, so that quality reaches a professional floor.
51. As the owner, I want Astra used only for Concepts, never for final models, so that no unmeasured or mushy output ships.
52. As the owner, I want each used CC0 base recorded with its source and licence, so that the game stays legally clean.

### Steal the Speed migration

53. As the owner, I want Steal the Speed moved onto the new boilerplate once it is ready, so that my live game benefits from every improvement.
54. As the owner, I want Steal the Speed's proven tooling ported to the boilerplate first, so that nothing that works today is lost.
55. As the owner, I want the next game chosen only after Steal the Speed launches, from trends and our own retention numbers, so that the second game builds on real data.

## Implementation Decisions

- **Order of work:**
  1. Port the Steal the Speed tooling into the boilerplate.
  2. Add the playing Tester and the Locked screen rule.
  3. Extract the starter game.
  4. Re-base Steal the Speed onto the boilerplate.
  5. Launch.
  6. Pick the next game.
- **Tooling to port from Steal the Speed** (generalised, no game-specific content):
  - the tiered done-ness table (T0–T3) and routing in the agent instructions;
  - the brief template, owners doc and design-system doc;
  - the Studio scenario runner and its sync proof, affected-scenario selection, core-scenario list and perf budget;
  - visual baselines and diffing;
  - the UI contract scan, with its wiring into `check` verified, since a drift was found;
  - the gate, the pre-commit hook and the headless service harness;
  - the QA skill.
  - The boilerplate's own extra skills (create-roblox-game, motion, texture-gen) stay.
- **Studio access:** the scenario runner drives the owner's already-open, logged-in Studio through StudioMCP and never launches Studio from the command line (doing so logged the owner out). One seat at a time, through the existing seat lock.
- **Starter game:**
  - Reuse the boilerplate's existing services where they already exist: shop, game passes, daily reward, leaderboard, inventory, tutorial, settings, telemetry, data, codes, playtime.
  - Port the genre-neutral pieces from Steal the Speed: UI kit, menu shell, HUD, quests, pets, notifications.
  - Stages, death, respawn and bosses go into a separate platformer genre module that a game can omit.
- **Theme:** one Theme module holds every colour, font and size. The house look is Steal the Speed's current colourful candy style. A Theme change is a Ticket-level event that reopens every Locked screen.
- **Locked screen:**
  - Approved reference captures are marked locked. Agents can never re-record a locked reference.
  - Any diff on a locked screen fails the gate unless the active Ticket explicitly reopens that screen.
  - Re-recording a reference requires the owner's yes on the validation page.
- **Device matrix:** a recent iPhone with notch and touch controls, a small Android, a tablet and a PC. Phone is the primary format: screens are designed and accepted on phone first.
- **Tester bot:**
  - It drives the real Humanoid with player-equivalent inputs along waypoints derived from the level data (closed-loop steering toward the next waypoint, jumping at take-off markers), not teleport commands.
  - It runs each stage at slow and fast speed.
  - It asserts checkpoint reach, no stuck or undesigned death, moving parts moving and carrying, and action effects.
  - It emits a rhythm report.
  - When a part cannot be played automatically, it checks state and visuals and flags the part for owner testing.
  - It records no video.
- **Rhythm thresholds:** start at 20 s without novelty, and two hard beats without a checkpoint. Tune them later from real player data.
- **Analytics:**
  - One reporting module wraps Roblox's built-in analytics: funnel, economy and custom events for session start and end, stage reached, screen opened, purchase and departure point.
  - No third-party provider for now (GameAnalytics only if a needed number is missing). This respects the zero-budget and no-free-for-now rules.
- **Level data is the single source for Plans and Tester routes.** Plans are generated from it, and the existing offline reachability tooling proves jumps before the Greybox.
- **Validation page:**
  - A private web page per validation round shows captures side by side, with yes/no and a comment per image.
  - Agents read answers from it.
- **3D:** per ADR 0001, models and animations come from rigged CC0 bases, modified only. Each base's source and licence are recorded in the asset docs.
- **Tickets** live as committed markdown under the tickets folder, per the issue-tracker doc.

## Testing Decisions

- A good test checks behaviour a player or the owner would notice (a jump is reachable, a purchase grants its reward, a screen matches its locked capture), never internals.
- **Three seams only.** New features attach to one of them; no new seam without an owner yes.
  1. **Headless rules (Lune).** Covers pure rules: shop, rewards, quests, data validation, analytics event shaping, rhythm-report maths. Prior art: the boilerplate's existing Lune suite and Steal the Speed's service harness and ~50 suites.
  2. **Studio scenario runner.** Covers everything visible: Tester playthroughs, device-matrix captures, Locked screen diffs, analytics events actually fired in play, idle motion on living things. Prior art: Steal the Speed's e2e scenarios, device directives, baselines and core-scenario list.
  3. **Offline level-data check.** Covers Plans generation and jump reachability before the Greybox. Prior art: the map skill's prove/reach/verify scripts and the spawn-island layout test.
- **Workers vs integrator:** workers run only `check` plus their affected scenarios. The integrator alone runs the full suite and the gate, once per batch.
- **The Tester is a different agent from the builder** and gets only the Ticket and the game.

## Out of Scope

- Choosing the next game's genre (after the Steal the Speed launch).
- Third-party analytics providers.
- Any paid tool, paid asset generation or free-for-now beta dependency.
- Publishing or uploads without the owner's explicit authorisation for that target.
- Video recording of Tester runs.
- Agent-sculpted or AI-generated final 3D models and hand-keyframed animations from scratch.
- New genre modules beyond platformer (simulator, tycoon) until a game needs one.

## Further Notes

- Glossary terms used: Ticket, Brief, Owner, Locked screen, Theme, Tester, Plan, Concept, Greybox.
- Root cause of the UI regressions: churn in the shared Theme and kit (Theme changed 67 times in 30 days, refactors touching 15–27 UI files, references re-recorded more than 15 times), not a rendering bug.
- Steal the Speed's agent instructions claim the UI contract scan runs inside `check`, but `check` does not call it. Fix this while porting.
- Studio tests require the owner's open, logged-in Studio. Schedule T2/T3 runs when the owner is at the machine.
