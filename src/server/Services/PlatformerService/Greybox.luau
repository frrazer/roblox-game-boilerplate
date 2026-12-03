--!strict
-- Builds a course's Greybox from its level data: one anchored part per platform and hazard, in a
-- Folder named "Platformer" under Workspace. Stage starts carry the PlatformerStage attribute, the last
-- platform PlatformerFinish, hazards PlatformerHazard; PlatformerService connects their touches.

local Greybox = {}

local COLOURS = {
	Platform = Color3.fromRGB(163, 162, 165),
	Checkpoint = Color3.fromRGB(75, 175, 110),
	Finish = Color3.fromRGB(230, 180, 50),
	Hazard = Color3.fromRGB(215, 60, 50),
}

type Box = { Name: string, Position: { number }, Size: { number } }
export type Course = { Folder: Folder, Checkpoints: { BasePart }, Finish: BasePart?, Hazards: { BasePart } }

local function part(box: Box, colour: Color3, parent: Instance): Part
	local block = Instance.new("Part")
	block.Name = box.Name
	block.Anchored = true
	block.Size = Vector3.new(box.Size[1], box.Size[2], box.Size[3])
	block.Position = Vector3.new(box.Position[1], box.Position[2], box.Position[3])
	block.Color = colour
	block.Material = Enum.Material.SmoothPlastic
	block.TopSurface = Enum.SurfaceType.Smooth
	block.BottomSurface = Enum.SurfaceType.Smooth
	block.Parent = parent
	return block
end

function Greybox.Build(level: any, parent: Instance): Course
	local folder = Instance.new("Folder")
	folder.Name = "Platformer"
	local course: Course = { Folder = folder, Checkpoints = {}, Finish = nil, Hazards = {} }
	for stageIndex, stage in level.Stages do
		for index, box in stage.Platforms do
			local last = stageIndex == #level.Stages and index == #stage.Platforms
			local colour = if index == 1
				then COLOURS.Checkpoint
				elseif last then COLOURS.Finish
				else COLOURS.Platform
			local block = part(box, colour, folder)
			if index == 1 then
				block:SetAttribute("PlatformerStage", stageIndex)
				course.Checkpoints[stageIndex] = block
			end
			if last then
				block:SetAttribute("PlatformerFinish", true)
				course.Finish = block
			end
		end
		for _, box in stage.Hazards or {} do
			local block = part(box, COLOURS.Hazard, folder)
			block.CanCollide = false
			block:SetAttribute("PlatformerHazard", true)
			table.insert(course.Hazards, block)
		end
	end
	folder.Parent = parent
	return course
end

return Greybox
