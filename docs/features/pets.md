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
| Config: roster, capacity, slots, starter, follow tuning, placeholder models | `src/shared/Pets/Config.luau` |
| Pure rules (grant, equip, unequip, clean, attribute, inventory list) | `src/shared/Pets/Rules.luau` |
| Pure follow geometry (slots, smoothing, bob, snap) | `src/shared/Pets/Follow.luau` |
| Server: owns `PlayerData.Pets`, `Grant` API, `EquipPet` requests, `EquippedPets` attribute | `src/server/Services/PetService/init.luau` |
| Client: followers for every player, glide and idle bob | `src/client/Controllers/PetController.luau` |
| Inventory menu (kit Shell): pets with Equip/Unequip, then shop items | `src/client/Controllers/UIController/Screens/Inventory.luau` |
| Packet | `EquipPet(id, on)` in `src/shared/Packets.luau`, replies `(ok, reason)`, 5 per second |
| Data | `Pets` in `src/server/Data/PlayerData.luau` (template and validation) |
| Headless tests | `tests/pets.luau` (rules, follow, config), `tests/pets-service.luau` (service through the harness) |
| Studio scenarios | `tests/e2e/inventory.luau` (all four devices), `tests/e2e/pet-follow.luau` |

## How the follow works

PetService writes the equipped ids as the `EquippedPets` player attribute (`"Pup,Kitty"`). Attributes replicate
to every client, so each client's PetController builds every player's followers locally in
`workspace.PetFollowers` (each model carries `PetId`, `PetOwner` = UserId and `PetSlot`). Every frame each pet
glides toward its slot behind its owner (`Follow.Slot`: rows of `PerRow`, `Distance` behind, `Spacing` apart),
with frame-rate independent smoothing (`Smoothing`), jumps straight there when further than `Teleport` (respawn,
teleport), faces the owner's heading and bobs (`Bob`, `BobSpeed`; off with Reduce motion). Followers are anchored
and never collide, touch or block raycasts; they hide while their owner is dead or not spawned. Nothing about the
follow is sent to the server.

## Models

A pet's `Model` names a Model in `ReplicatedStorage.PetModels` (`Config.ModelFolder`). When that folder or model is
missing, the client builds `Config.Placeholders[Model]` from primitives: a ball or block body in the pet's colour,
two eyes on its front (-Z) and optional ears. Ticket 20 brings rigged CC0 bases (ADR 0001): put each in the folder
under the pet's `Model` name with its front facing -Z and its pivot at its centre; no code changes. Animating a rig
(walk, idle) is that ticket's work.

## Add a pet

Add an entry to `Pets` (`Name`, `Order`, `Model`) and, until its model exists, a `Placeholders` entry under the
same `Model` name. `tests/pets.luau` checks every pet has both. Hand it out with `PetService:Grant` from the feature
that rewards it.

## Test

- Headless: `pnpm run check` runs both suites.
- Studio: join; the Pup follows you and bobs when you stand still. Open Items (Inventory): Pets shows
  `Following 1/3`, the Pup row has a check and Unequip; tap it, the Pup disappears; tap Equip, it comes back.
- Scenarios: `pnpm run studio:test --only inventory,pet-follow`.
- Live only: other players seeing your pets needs a multi-client test (Studio's server test with two players, or
  the test universe); saving across rejoins needs DataStore access (docs/release.md).

## Remove

Delete `src/shared/Pets/`, `PetService/`, `PetController.luau`, both test suites and their lines in
`tests/run.luau`, both scenarios, the `EquipPet` packet, `Pets` in `PlayerData` (old saves keep it harmlessly),
the registry lines, and the Pets section of `Screens/Inventory.luau`.
