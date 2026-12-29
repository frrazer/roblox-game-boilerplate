--@ scenario stage-play-slow
--@ fresh
-- The Tester (GLOSSARY.md) plays the sample course at the slow speed (Config.Tester.Speeds.Slow, the base walk
-- speed) with player inputs only: H.playCourse steers Humanoid:Move and presses Jump along the legs Route.Plan
-- derives from the level data. It refuses a stage on a missed checkpoint, a stuck character, a missed jump or a
-- death no designed hazard caused. On stage 2 it walks onto the hazard strip once on purpose (a Route Probe):
-- the strip must kill and the character must respawn on the stage 2 start pad before the stage is replayed.
-- The step value lists each stage's verdict and the owner tests.
--@ step Server Tester speed
do
	return H.setTesterSpeed(H.platformer().Config.Tester.Speeds.Slow)
end
--@ step Client Play the course
do
	return H.testerRun(H.platformer().Config.Tester.Speeds.Slow)
end
--@ capture finish
