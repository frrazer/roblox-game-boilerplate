--!strict

-- Toasts: THE notification stack on a mounted screen. Each toast is a cream card (one cocoa outline, no drop
-- edge) with up to two lines of Small cocoa text, placed by Layout.Toasts: small, at the top and centred under the
-- coin counter (and under the tutorial card while one shows), newest at the bottom. Past its capacity the
-- oldest toast goes. Toasts never take taps. The screen owns their timing: it destroys each handle Show returns.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Guide = require(script.Parent.Guide)
local Layout = require(script.Parent.Parent.Layout)
local Motion = require(script.Parent.Parent.Motion)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Toasts = {}

function Toasts.new(props: Types.ToastsProps): Types.Toasts
	local root = props.Root
	local shown: { Types.Handle } = {}
	local fit: Types.Fit? = nil
	local max = props.Max
	local guide = false

	local function place()
		local current = fit
		if not current then
			return
		end
		local _, _, capacity = Layout.Toasts(current, #shown, guide)
		local limit = math.min(capacity, max or capacity)
		while #shown > limit do
			local oldest = table.remove(shown, 1) :: Types.Handle
			oldest:Destroy()
		end
		local positions, size = Layout.Toasts(current, #shown, guide)
		for index, toast in shown do
			toast.Instance.Position = UDim2.fromOffset(positions[index].X, positions[index].Y)
			toast.Instance.Size = UDim2.fromOffset(size.X, size.Y)
		end
	end

	local function make(text: string): Types.Handle
		local toastTrove = Trove.new()
		local frame = toastTrove:Add(Primitives.Frame("Toast")) :: Frame
		frame.Name = "Toast"
		frame.Active = false
		local body = Primitives.Frame("Toast")
		body.Name = "Body"
		body.AnchorPoint = Vector2.new(0.5, 0.5)
		body.Position = UDim2.fromScale(0.5, 0.5)
		body.Size = UDim2.fromScale(1, 1)
		body.Parent = frame
		local pop = Primitives.Scale(body, "PopScale")
		local plate = Primitives.Plate("Toast", nil, Theme.Look.Radius, Theme.Look.Line)
		plate.Surface.Size = UDim2.fromScale(1, 1)
		plate.Surface.ZIndex = Theme.ZIndex.Base
		Primitives.Paint(plate, Theme.Plates.Display, false, false)
		plate.Surface.Parent = body
		local label = Primitives.Label("Small", Theme.Plates.Display, "Toast")
		label.Name = "Label"
		label.TextWrapped = true
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
		local inset = Theme.Space.M
		label.Position = UDim2.fromOffset(inset, 0)
		label.Size = UDim2.new(1, -inset - inset, 1, 0)
		-- Fredoka's line is 1.21 times its text size: tightened, or the second line is dropped without an ellipsis.
		label.LineHeight = 0.85
		label.ZIndex = Theme.ZIndex.Content
		label.Text = text
		label.Parent = body

		local handle = {} :: Types.Handle
		handle.Instance = frame
		function handle.Destroy(_self: Types.Handle)
			local index = table.find(shown, handle)
			if index then
				table.remove(shown, index)
			end
			toastTrove:Destroy()
			if index then
				place()
			end
		end
		frame.Parent = root.Frame
		Motion.Pop(pop)
		return handle
	end

	-- Stack under the tutorial card while one shows.
	local unwatch = Guide.Watch(function(next: boolean)
		guide = next
		place()
	end)

	local toasts = {} :: Types.Toasts
	function toasts.SetMax(_self: Types.Toasts, count: number)
		max = count
		place()
	end
	function toasts.Show(_self: Types.Toasts, text: string): Types.Handle
		local handle = make(text)
		table.insert(shown, handle)
		place()
		return handle
	end
	function toasts.Destroy(_self: Types.Toasts)
		unwatch()
		for _, toast in table.clone(shown) do
			toast:Destroy()
		end
	end
	root:OnFit(function(next: Types.Fit)
		fit = next
		place()
	end)
	return toasts
end

return Toasts
