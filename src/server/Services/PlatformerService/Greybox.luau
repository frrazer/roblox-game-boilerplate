--!strict
-- Builds a course's Greybox from its level data: one anchored part per platform and hazard, in a
-- Folder named "Platformer" under Workspace. Stage starts carry the PlatformerStage attribute, the last
-- platform PlatformerFinish, hazards PlatformerHazard; PlatformerService connects their touches.
-- Moving parts (balls, PlatformerMover and PlatformerHazard) start at their path's first point; pickups
-- (PlatformerPickup) sit where Reach.Parts puts them. Neither collides.

local Greybox = {}

local COLOURS = {
	Platform = Color3.fromRGB(163, 162, 165),
	Checkpoint = Color3.fromRGB(75, 175, 110),
	Finish = Color3.fromRGB(230, 180, 50),
	Hazard = Color3.fromRGB(215, 60, 50),
	Pickup = Color3.fromRGB(70, 150, 235),
}

type Box = { Name: string, Position: { number }, Size: { number } }
export type Course = {
	Folder: Folder,
	Checkpoints: { BasePart },
	Finish: BasePart?,
	Hazards: { BasePart },
	Movers: { { Part: BasePart, Mover: any } },
	Pickups: { { Part: BasePart, Pickup: any } },
}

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

-- `parts` is Reach.Parts(level, movement): the movers' and pickups' boxes.
function Greybox.Build(level: any, parent: Instance, parts: { any }): Course
	local folder = Instance.new("Folder")
	folder.Name = "Platformer"
	local course: Course =
		{ Folder = folder, Checkpoints = {}, Finish = nil, Hazards = {}, Movers = {}, Pickups = {} }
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
	for _, entry in parts do
		if entry.Kind == "Mover" then
			local mover = entry.Mover
			local block = part(
				{ Name = mover.Name, Position = mover.Path[1], Size = mover.Size },
				COLOURS.Hazard,
				folder
			)
			block.Shape = Enum.PartType.Ball
			block.CanCollide = false
			block:SetAttribute("PlatformerHazard", true)
			block:SetAttribute("PlatformerMover", true)
			table.insert(course.Hazards, block)
			table.insert(course.Movers, { Part = block :: BasePart, Mover = mover })
		else
			local block = part(entry.Box, COLOURS.Pickup, folder)
			block.Material = Enum.Material.Neon
			block.CanCollide = false
			block:SetAttribute("PlatformerPickup", true)
			table.insert(course.Pickups, { Part = block :: BasePart, Pickup = entry.Pickup })
		end
	end
	folder.Parent = parent
	return course
end

return Greybox
