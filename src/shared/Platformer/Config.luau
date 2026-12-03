--!strict
-- Platformer genre module (docs/features/platformer.md). Delete src/shared/Platformer,
-- src/server/Services/PlatformerService, src/client/Controllers/PlatformerController.luau and
-- tools/platformer to remove it; the core game does not depend on it.

return table.freeze({
	-- The character the offline check proves jumps for. PlatformerService applies JumpPower to every
	-- character, so the proof matches the game. Gravity is Workspace.Gravity's default; WalkSpeed is the
	-- base speed (GameConfig.WalkSpeed), which items only raise.
	Movement = table.freeze({
		Gravity = 196.2,
		JumpPower = 50,
		WalkSpeed = 16,
		-- Rises up to this height are walked, not jumped (Roblox auto-step).
		AutoStep = 2,
		-- Narrowest platform top a character can stand on.
		MinStand = 4,
	}),
	-- A jump is comfortable when its gap and rise stay within this share of the maximum;
	-- above it the check warns (Tight), above the maximum it fails (Impossible).
	Comfort = 0.85,
	-- A character whose root falls below this height dies and respawns at its stage start.
	KillY = -30,
	-- Studs above a stage's start pad where the respawned character is placed.
	RespawnHeight = 3,
})
