--!strict
-- The spring, wave and stride curves. Pure rules.
-- Motion: the spring settles on its target without overshoot, whatever the frame rate.
local Motion = require("../../../src/shared/Features/Animated/Motion")
for _, dt in { 1 / 240, 1 / 60, 1 / 10, 1 } do
	local position, velocity, peak = 0, 0, 0
	for _ = 1, math.ceil(3 / dt) do
		position, velocity = Motion.Spring(position, velocity, 2, 1.5, dt)
		peak = math.max(peak, position)
	end
	assert(math.abs(position - 2) < 1e-3 and peak <= 2 + 1e-9)
end
assert(math.abs(Motion.Wave(0.25, 1, 3, 0) - 3) < 1e-9 and math.abs(Motion.Wave(0, 1, 3, 0)) < 1e-9)
assert(math.abs(Motion.Stride(0.9, 3, 10) - 0.2) < 1e-9)

print("PASS animated rules")
return true
