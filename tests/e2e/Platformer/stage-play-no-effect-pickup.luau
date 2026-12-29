--@ scenario stage-play-no-effect-pickup
--@ fresh
-- Proves a pickup with no effect fails the run: the pickup's touch (Config.Tester.NoEffectPickup) is turned off,
-- the Tester walks onto it and must refuse its stage with NoEffect naming it, from the humanoid's JumpPower.
-- The last step turns the touch back on.
--@ step Server Disable the pickup
do
	return H.disableCoursePickup(H.platformer().Config.Tester.NoEffectPickup, true)
end
--@ step Server Tester speed
do
	return H.setTesterSpeed(H.platformer().Config.Tester.Speeds.Slow)
end
--@ step Client The Tester refuses the pickup's stage
do
	local P = H.platformer()
	local name = P.Config.Tester.NoEffectPickup
	local verdict = H.playCourse(P.Config.Tester.Speeds.Slow)
	H.check(not verdict.Ok, `passed with {name} disabled: {table.concat(verdict.Lines, " | ")}`)
	local refused
	for _, stage in verdict.Stages do
		if stage.Status == "fail" then
			refused = stage
			break
		end
	end
	H.check(
		refused
			and string.find(refused.Reason, "NoEffect", 1, true)
			and string.find(refused.Reason, name, 1, true),
		`refused for another reason: {table.concat(verdict.Lines, " | ")}`
	)
	return verdict.Lines
end
--@ step Server Turn the pickup back on
do
	return H.disableCoursePickup(H.platformer().Config.Tester.NoEffectPickup, false)
end
