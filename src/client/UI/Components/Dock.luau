--!strict

-- Dock: THE HUD layout on a mounted screen. Keys go down the right edge in the order added, above the touch
-- Jump button (on a phone: smaller, split between a right column above Jump and a left column above the
-- thumbstick, Layout.Keys); the Top item (the coin counter) sits top-centre, clear of them (Layout.Top). Nothing
-- is placed by the screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Layout = require(script.Parent.Parent.Layout)
local Primitives = require(script.Parent.Parent.Primitives)
local Types = require(script.Parent.Parent.Types)

local Dock = {}

function Dock.new(props: Types.DockProps): Types.Dock
	local trove = Trove.new()
	local keys: { Types.Handle } = {}
	local scales: { [Types.Handle]: UIScale } = {}
	local fit: Types.Fit? = nil
	local top = props.Top
	if top then
		trove:Add(top)
		top.Instance.AnchorPoint = Vector2.zero
		top.Instance.Parent = props.Root.Frame
	end

	local function place()
		if not fit then
			return
		end
		local positions, size = Layout.Keys(fit, #keys)
		for index, key in keys do
			key.Instance.AnchorPoint = Vector2.zero
			key.Instance.Position = UDim2.fromOffset(positions[index].X, positions[index].Y)
			scales[key].Scale = size.Y / key.Instance.Size.Y.Offset
		end
		if top then
			local pill = top.Instance.Size
			local at = Layout.Top(fit, Vector2.new(pill.X.Offset, pill.Y.Offset), positions, size)
			top.Instance.Position = UDim2.fromOffset(at.X, at.Y)
		end
	end

	local dock = {} :: Types.Dock
	function dock.Add(_self: Types.Dock, handle: Types.Handle)
		table.insert(keys, handle)
		trove:Add(handle)
		scales[handle] = Primitives.Scale(handle.Instance :: any, "DockScale")
		handle.Instance.Parent = props.Root.Frame
		place()
	end
	function dock.Destroy(_self: Types.Dock)
		trove:Destroy()
		table.clear(keys)
		table.clear(scales)
	end
	props.Root:OnFit(function(next: Types.Fit)
		fit = next
		place()
	end)
	return dock
end

return Dock
