# House boilerplate

Shared language for how games built from this boilerplate are specified, built and accepted.

## Work

**Ticket**:
One need the owner writes from the player's point of view, in a sentence; it says what, never how.
_Avoid_: Task, issue, story

**Brief**:
The technical work order an orchestrator derives from a ticket for one worker agent, following the brief template.
_Avoid_: Ticket, prompt, spec

**Owner**:
The person who writes tickets and accepts results by playing and viewing captures; never reads code.
_Avoid_: Developer, user

## Acceptance

**Locked screen**:
A screen the owner approved; its reference captures are frozen until a ticket reopens it.
_Avoid_: Validated UI, final screen

**Theme**:
The single file of colours, fonts and sizes every screen draws from; changing it reopens every locked screen.
_Avoid_: Tokens, skin, art direction

**Plan**:
An overview, top and side view drawn from the level's real data, with measured jump distances; the shape the owner approves.
_Avoid_: Mockup, maquette, concept

**Concept**:
An unmeasured AI-painted image (Astra) that fixes the look of a level, prop or screen; never used for distances.
_Avoid_: Mockup, maquette, plan

**Greybox**:
The playable, undecorated block version of a level, where the owner judges fun before any art is made.
_Avoid_: Blockout, whitebox, prototype

**Tester**:
The agent that checks one specific part of the game, playing it as a player would where it can, and accepts or rejects it; never the agent that built it. What it cannot play, the owner tests.
_Avoid_: Reviewer, QA bot
