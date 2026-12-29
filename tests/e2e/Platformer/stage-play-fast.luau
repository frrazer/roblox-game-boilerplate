--@ scenario stage-play-fast
--@ fresh
-- The Tester plays the sample course at the fast speed (Config.Tester.Speeds.Fast, the SpeedBoots walk speed):
-- longer jumps, the risk is overshooting small platforms. Same inputs and refusals as stage-play-slow.
--@ step Server Tester speed
do
	return H.setTesterSpeed(H.platformer().Config.Tester.Speeds.Fast)
end
--@ step Client Play the course
do
	return H.testerRun(H.platformer().Config.Tester.Speeds.Fast)
end
--@ capture finish
