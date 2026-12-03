# Pets

Players collect pets, equip some of them and show them off: equipped pets follow their player, and every player
sees everyone's pets. Ported from Steal the Speed without its game rules (no steal, speed multiplier, chests,
fusion, bosses or worlds).

## Rules

- **Collect.** A pet is collected only by server code: `PetService:Grant(player, id)` from a reward, an egg, a
  quest or a shop feature. It returns `(ok, reason)`: `Ok`, `NotLoaded`, `UnknownPet` or `Full`. Never pass a
  client-chosen id without checking it first. The caller tells the player (a notification) what happened.
- **Inventory capacity.** `Config.Capacity` (50) copies in all; every copy counts, duplicates included. A grant
  past it is refused with `Full` and changes nothing.
- **Duplicates.** Owning the same pet twice stacks copies (`Owned.Pup = 2`); each copy can be equipped, so two Pups
  can follow at once.
- **Equip slots.** `Config.EquipSlots` (3) pets follow at once. Equipping a fourth is refused with `SlotsFull`;
  equipping more copies than owned with `AllEquipped`. Unequipping removes one copy and never removes the pet.
- **Starter pet.** `Config.StarterPet` (`Pup`) is granted and equipped once per player on their first join,
  recorded as `Redeemed.Pet_Starter` in the same frame. `""` turns it off.
- **Saved data** (`PlayerData.Pets`): `{ Owned = { [id] = copies }, Equipped = { id, ... } }`. On every join
  PetService cleans it: equipped entries that are unknown, not owned or over the slots are dropped; owned copies of
  a pet removed from the config are kept (re-adding it gives them back) and still count toward the capacity.
  Pet ids are saved: never rename one, never use a comma.

## Files

| Part | File |
| --- | --- |
| Config: roster (with `Living`), capacity, slots, starter, follow tuning, placeholder models, idle and reaction motion | `src/shared/Pets/Config.luau` |
| Pure rules (grant, equip, unequip, clean, attribute, inventory list) | `src/shared/Pets/Rules.luau` |
| Pure follow geometry (slots, smoothing, snap) | `src/shared/Pets/Follow.luau` |
| Pure living motion (idle bob/sway/wag, reaction hop and spin, the liveness check) | `src/shared/Pets/Living.luau` |
| File-backed models (CC0 bases, ids filled after upload) | `src/shared/Pets/Models/<Model>.model.json`, built by `assets/source/pets/<Model>/build_*.py` |
| Server: owns `PlayerData.Pets`, `Grant` API, `EquipPet` requests, `EquippedPets` attribute | `src/server/Services/PetService/init.luau` |
| Client: followers for every player, glide, idle motion and reactions | `src/client/Controllers/PetController.luau` |
| Inventory menu (kit Shell): pets with Equip/Unequip, then shop items | `src/client/Controllers/UIController/Screens/Inventory.luau` |
| Packet | `EquipPet(id, on)` in `src/shared/Packets.luau`, replies `(ok, reason)`, 5 per second |
| Data | `Pets` in `src/server/Data/PlayerData.luau` (template and validation) |
| Headless tests | `tests/pets.luau` (rules, follow, config), `tests/pets-service.luau` (service through the harness), `tests/pets-living.luau` (idle, reaction, liveness check) |
| Studio scenarios | `tests/e2e/inventory.luau` (all four devices), `tests/e2e/pet-follow.luau`, `tests/e2e/pet-closeup.luau` (idle moves, jump reaction, close-up capture) |

## How the follow works

PetService writes the equipped ids as the `EquippedPets` player attribute (`"Pup,Kitty"`). Attributes replicate
to every client, so each client's PetController builds every player's followers locally in
`workspace.PetFollowers` (each model carries `PetId`, `PetOwner` = UserId and `PetSlot`). Every frame each pet
glides toward its slot behind its owner (`Follow.Slot`: rows of `PerRow`, `Distance` behind, `Spacing` apart),
with frame-rate independent smoothing (`Smoothing`), jumps straight there when further than `Teleport` (respawn,
teleport) and faces the owner's heading. Followers are anchored
and never collide, touch or block raycasts; they hide while their owner is dead or not spawned. Nothing about the
follow is sent to the server.

## Nothing static (living pets)

Every pet entry says `Living` (true for a creature). A living pet's `Motion[Model]` has an `Idle` (bob in studs,
sway roll and tail wag in degrees, each with a speed in cycles per second) and a `React` (hop height, spin in
turns, duration). PetController plays the idle every frame, slots out of step with each other, and the reaction
when the pet is equipped (a pet new in its slot) and each time its owner jumps. Wag moves the model's `WagPart`
(a `Tail` MeshPart) about its `Pivot` attachment; placeholders have no tail and only bob and sway. Reduce motion
turns idle and reactions off. `tests/pets-living.luau` fails when a pet does not set `Living`, or a living pet has
no idle motion that moves or no reaction (`Living.Problems`), so nothing living ships static.

## Models

A pet's `Model` names a Model in `ReplicatedStorage.Pets.Models` (`Config.ModelFolder`, from
`src/shared/Pets/Models/`). The client uses it once every MeshPart in it has a MeshId; while that folder or model is
missing or a MeshId is empty (not uploaded yet), it builds `Config.Placeholders[Model]` from primitives: a ball or
block body in the pet's colour, two eyes on its front (-Z) and optional ears. Models start from rigged CC0 bases
(ADR 0001; base, author, licence in `docs/assets.md`): front along -Z, pivot (`WorldPivot`) at the centre.

`Pup` comes from Quaternius' CC0 Dog (`assets/source/pets/Pup/`): `build_pup.py` (headless Blender) recolours it
with a five-colour candy palette, enlarges the head, scales it to 2.6 studs and splits it into `Body` and `Tail`; it
writes the upload files (`out/PupBody.glb`, `out/PupTail.glb`, `out/palette.png`), a close-up render
(`out/closeup.png`) and `src/shared/Pets/Models/Pup.model.json` with empty ids. After the owner-authorized upload
(both GLBs as `Model`, the palette as `Image`), put the inserted MeshParts' MeshIds and the Image id in
`assets/source/pets/Pup/roblox-ids.json` (`{ "Body", "Tail", "Texture" }`) and rerun the job: no code changes.

## Add a pet

Add an entry to `Pets` (`Name`, `Order`, `Model`) and, until its model exists, a `Placeholders` entry under the
same `Model` name. `tests/pets.luau` checks every pet has both. Hand it out with `PetService:Grant` from the feature
that rewards it.

## Test

- Headless: `pnpm run check` runs both suites.
- Studio: join; the Pup hops and spins as it is equipped, follows you, bobs and sways when you stand still and
  hops and spins each time you jump. Open Items (Inventory): Pets shows
  `Following 1/3`, the Pup row has a check and Unequip; tap it, the Pup disappears; tap Equip, it comes back.
- Scenarios: `pnpm run studio:test --only inventory,pet-follow,pet-closeup`.
- Live only: other players seeing your pets needs a multi-client test (Studio's server test with two players, or
  the test universe); saving across rejoins needs DataStore access (docs/release.md).

## Remove

`pnpm run feature:remove pets --dry-run`, then without `--dry-run`, then `pnpm run check`. The list
(`tools/features/features.json`) deletes `src/shared/Pets/`, `assets/source/pets/`, `PetService/`,
`PetController.luau`, the suites and scenarios with their `tests/run.luau` and `qa/affected.json` lines, the registry
lines, and the marked `pets` blocks (`EquipPet`, `PlayerData.Pets`, the Pets section of `Screens/Inventory.luau`,
`/pet` and the pets reset in `DebugService`). It removes the tutorial too (it equips a pet). Old saves keep `Pets`
harmlessly.
