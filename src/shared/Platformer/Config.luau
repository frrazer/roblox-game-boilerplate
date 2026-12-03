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
	-- The Tester (Route.luau, tests/e2e/stage-play-*.luau): plays the course with player inputs only.
	Tester = table.freeze({
		-- Walk speeds it plays at, both a player's: the base speed (GameConfig.WalkSpeed) and the
		-- SpeedBoots speed (ShopCatalog Effect.WalkSpeed).
		Speeds = table.freeze({ Slow = 16, Fast = 24 }),
		-- A stage is refused when the character gets no `Progress` studs closer to its target for this long.
		StuckSeconds = 3,
		Progress = 0.5,
		-- A stage that takes longer than this is refused.
		StageSeconds = 40,
		-- Jump when the root is this close to the takeoff platform's edge.
		EdgeInset = 0.5,
		-- Straight run before a takeoff edge, in studs.
		RunUp = 2.5,
		-- Landing aims stay this far from hazards.
		HazardClearance = 3,
		-- Attempts at one jump (landing back on the takeoff platform) before the stage is refused.
		JumpAttempts = 3,
		-- Deaths on a designed hazard tolerated per stage (respawn at its start, replay it) before refusal.
		HazardRetries = 1,
		-- A hazard lying on a platform is walked onto once on purpose (Route Probe): it must kill within this
		-- many seconds, and the character must be back on the stage's start pad within RespawnSeconds.
		HazardTouchSeconds = 4,
		RespawnSeconds = 20,
		-- The out-of-reach variant: this platform moved by Offset, far beyond any jump.
		OutOfReach = table.freeze({ Platform = "Step3", Offset = table.freeze({ -20, 0, 0 }) }),
		-- A moving part passes when it travels at least MoverTravel studs from where it was first seen,
		-- sampled every MoverSample seconds for at least MoverSeconds of its stage; less is a frozen part.
		MoverSeconds = 1.5,
		MoverSample = 0.1,
		MoverTravel = 1,
		-- After walking onto a pickup, how long the Tester waits for its effect on the humanoid.
		PickupSeconds = 1,
		-- The failing variants: this moving part frozen in place, this pickup's touch disabled.
		FrozenMover = "Ball",
		NoEffectPickup = "JumpBoost",
	}),
	-- The Plan angles, in degrees: the overview's three-quarter view from the -X -Z side, looking down. Read by
	-- tools/platformer/Plans.luau (the overview Plan) and the final-capture scenario's camera
	-- (tests/e2e/level-final.luau, H.planCamera), so captures and Plans compare like with like.
	Plans = table.freeze({ Yaw = 20, Pitch = 35 }),
	-- Moving parts (level data Movers): a root this far outside a part's radius is safe; closer kills.
	Mover = table.freeze({ HitReach = 1.5 }),
	-- Rhythm report (Rhythm.luau): beats are classified from level data and timed at each Tester speed.
	Rhythm = table.freeze({
		-- Alert when this long passes in a stage with no novelty (a checkpoint, a hard beat, or the
		-- first sight of a hazard, moving part or pickup).
		NoveltySeconds = 20,
		-- Alert when a stage holds this many hard beats: that many with no checkpoint between them.
		HardBeatsWithoutCheckpoint = 2,
		-- A jump is hard when its gap is at least this share of its range at the tested speed...
		HardReach = 0.7,
		-- ...or its landing top is this small (studs squared)...
		NarrowArea = 16,
		-- ...or a hazard or moving part's path is within this many studs of the landing.
		HazardNear = 2,
		-- A landing at least this large (studs squared) is a rest beat, like a walk or a checkpoint.
		RestArea = 64,
	}),
})
