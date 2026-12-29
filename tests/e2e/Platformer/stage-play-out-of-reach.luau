--@ scenario stage-play-out-of-reach
--@ fresh
-- Proves the Tester can fail: one Greybox platform (Config.Tester.OutOfReach) is moved beyond any jump, the
-- Tester still plays the designed route from the level data, and it must refuse that platform's stage. Passes
-- only when the refusal names the moved platform; the last step puts the platform back.
--@ step Server Move one platform out of reach
do
	local fixture = H.platformer().Config.Tester.OutOfReach
	return H.moveCoursePlatform(fixture.Platform, fixture.Offset)
end
--@ step Server Tester speed
do
	return H.setTesterSpeed(H.platformer().Config.Tester.Speeds.Slow)
end
--@ step Client The Tester refuses the stage
do
	local P = H.platformer()
	local fixture = P.Config.Tester.OutOfReach
	local verdict = H.playCourse(P.Config.Tester.Speeds.Slow)
	H.check(
		not verdict.Ok,
		`passed with {fixture.Platform} out of reach: {table.concat(verdict.Lines, " | ")}`
	)
	local refused
	for _, stage in verdict.Stages do
		if stage.Status == "fail" then
			refused = stage
			break
		end
	end
	H.check(
		refused and string.find(refused.Reason, fixture.Platform, 1, true),
		`refused for another reason: {table.concat(verdict.Lines, " | ")}`
	)
	return verdict.Lines
end
--@ step Server Put the platform back
do
	local fixture = H.platformer().Config.Tester.OutOfReach
	local offset = fixture.Offset
	return H.moveCoursePlatform(fixture.Platform, { -offset[1], -offset[2], -offset[3] })
end
