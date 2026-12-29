--!strict

-- Notice: what a toast and the tutorial card are drawn with. A blue plate, and at its left end a coloured block its icon
-- bursts out of. The owner of `Slot` places it and says how much of it the notice takes; it never takes taps.
local Motion = require(script.Parent.Parent.Motion)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Notice = {}

export type Notice = {
	Slot: Frame,
	Face: Frame, -- the words go here
	Left: number, -- where they start
	Extent: (words: number) -> number, -- how wide a notice with words that wide is
	Set: (icon: string, block: Types.Plate) -> (),
	Width: (width: number) -> (),
	Enter: () -> (), -- drops in from the screen's top edge
	Leave: () -> (), -- goes back up (Theme.Motion.Drop seconds)
}

function Notice.new(name: string, kit: string): Notice
	local s, space, layer = Theme.Size, Theme.Space, Theme.ZIndex
	local slot = Primitives.Frame(kit)
	slot.Name = name
	slot.Active = false
	local middle, away = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, -1)
	local body = Primitives.Frame(kit)
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = middle
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = slot
	local plate = Primitives.Plate(kit, Theme.Plates.Toast)
	plate.Surface.Parent = body
	local block = Primitives.Plate(kit, Theme.Plates.Quiet)
	block.Surface.Name = "Block"
	block.Surface.Size = UDim2.new(0, s.NoticeBlock, 1, 0)
	block.Surface.ZIndex = layer.Content
	block.Surface.Parent = body
	local icon = Primitives.Lifted(kit)
	icon.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Frame.Position = middle
	icon.Frame.Size = UDim2.fromScale(Theme.Look.Burst, Theme.Look.Burst)
	icon.Frame.Parent = block.Face
	local pop = Primitives.Scale(icon.Frame, "PopScale")
	local left = s.NoticeBlock + space.S

	return {
		Slot = slot,
		Face = plate.Face,
		Left = left,
		Extent = function(words: number): number
			return left + words + space.M + space.M
		end,
		Set = function(name: string, colours: Types.Plate)
			icon.Set(name)
			Primitives.Paint(block, colours)
		end,
		Width = function(width: number)
			body.Size = UDim2.new(0, width, 1, 0)
		end,
		Enter = function()
			body.Position = away
			Motion.Tween(body, Theme.Motion.Drop, { Position = middle }, Enum.EasingStyle.Back)
			Motion.Pop(pop, Theme.Motion.IconFrom)
		end,
		Leave = function()
			Motion.Tween(body, Theme.Motion.Drop, { Position = away })
		end,
	}
end

return Notice
