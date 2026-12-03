--!strict

-- Dock: THE HUD layout on a mounted screen. Keys go down the right edge in the order added, above the touch
-- Jump button, and wrap into another column on short screens (Layout.Keys); the Top item (the coin counter)
-- sits top-centre, clear of them (Layout.Top). Nothing is placed by the screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Layout = require(script.Parent.Parent.Layout)
local Types = require(script.Parent.Parent.Types)

local Dock = {}

function Dock.new(props: Types.DockProps): Types.Dock
	local trove = Trove.new()
	local keys: { Types.Handle } = {}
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
		local positions = Layout.Keys(fit, #keys)
		for index, key in keys do
			key.Instance.AnchorPoint = Vector2.zero
			key.Instance.Position = UDim2.fromOffset(positions[index].X, positions[index].Y)
		end
		if top then
			local size = top.Instance.Size
			local at = Layout.Top(fit, Vector2.new(size.X.Offset, size.Y.Offset), positions)
			top.Instance.Position = UDim2.fromOffset(at.X, at.Y)
		end
	end

	local dock = {} :: Types.Dock
	function dock.Add(_self: Types.Dock, handle: Types.Handle)
		table.insert(keys, handle)
		trove:Add(handle)
		handle.Instance.Parent = props.Root.Frame
		place()
	end
	function dock.Destroy(_self: Types.Dock)
		trove:Destroy()
		table.clear(keys)
	end
	props.Root:OnFit(function(next: Types.Fit)
		fit = next
		place()
	end)
	return dock
end

return Dock
