--@ scenario level-final
--@ fresh
-- Final captures (docs/level-pipeline.md, step 6): the built sample course from the three Plan views, so the
-- owner compares them with the approved Concept and the Plans (`pnpm run level:prove`) like with like. The
-- camera comes from H.planCamera, whose overview angles (yaw 20, pitch 35 degrees) are Config.Plans, the same
-- values tools/platformer/Plans.luau draws the overview Plan with. The GUI is hidden for the shots and put
-- back at the end. Captures: level-overview, level-top, level-side. Not yet run live.
--@ step Client course built, GUI hidden
do
	local player = H.player()
	H.character()
	local course = H.waitFor("Platformer course", 30, function()
		return workspace:FindFirstChild("Platformer")
	end)
	local parts = 0
	for _, part in course:GetDescendants() do
		if part:IsA("BasePart") then
			parts += 1
		end
	end
	H.check(parts > 0, "the course has no parts")
	local hidden = {}
	for _, gui in player.PlayerGui:GetChildren() do
		if gui:IsA("ScreenGui") and gui.Enabled then
			gui:SetAttribute("QA_PlanHidden", true)
			gui.Enabled = false
			table.insert(hidden, gui.Name)
		end
	end
	return { parts = parts, hidden = hidden }
end
--@ step Client overview camera
do
	return H.planCamera("overview")
end
--@ capture level-overview
--@ step Client top camera
do
	return H.planCamera("top")
end
--@ capture level-top
--@ step Client side camera
do
	return H.planCamera("side")
end
--@ capture level-side
--@ step Client camera and GUI back
do
	H.releaseCamera()
	for _, gui in H.player().PlayerGui:GetChildren() do
		if gui:GetAttribute("QA_PlanHidden") then
			gui:SetAttribute("QA_PlanHidden", nil)
			gui.Enabled = true
		end
	end
	return "camera released, GUI shown"
end
