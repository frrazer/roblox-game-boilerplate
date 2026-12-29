--@ scenario stage-play-frozen-mover
--@ fresh
-- Proves a frozen moving part fails the run: the server's moving ball (Config.Tester.FrozenMover) is swapped for
-- a still copy, the Tester plays the course and must refuse stage 1 with FrozenMover naming the ball, from the
-- positions it sampled. The last step puts the moving ball back.
--@ step Server Freeze the moving ball
do
	return H.freezeCourseMover(H.platformer().Config.Tester.FrozenMover, true)
end
--@ step Server Tester speed
do
	return H.setTesterSpeed(H.platformer().Config.Tester.Speeds.Slow)
end
--@ step Client The Tester refuses the frozen ball's stage
do
	local P = H.platformer()
	local name = P.Config.Tester.FrozenMover
	local verdict = H.playCourse(P.Config.Tester.Speeds.Slow)
	H.check(not verdict.Ok, `passed with {name} frozen: {table.concat(verdict.Lines, " | ")}`)
	local refused = verdict.Stages[1]
	H.check(
		refused.Status == "fail"
			and string.find(refused.Reason, "FrozenMover", 1, true)
			and string.find(refused.Reason, name, 1, true),
		`refused for another reason: {table.concat(verdict.Lines, " | ")}`
	)
	return verdict.Lines
end
--@ step Server Put the moving ball back
do
	return H.freezeCourseMover(H.platformer().Config.Tester.FrozenMover, false)
end
