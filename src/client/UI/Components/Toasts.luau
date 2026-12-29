--!strict

-- Toasts: THE notification stack on a mounted screen. Each toast is a Notice as wide as its words (up to two lines),
-- coloured by what it says (Theme.Notice), that drops from the screen's top edge into its slot of Layout.Toasts: top and
-- centred (under the tutorial card while one shows), newest at the bottom; one on the header of an open menu. Past its
-- capacity the oldest toast goes. Toasts never take taps. The screen owns their timing: Leave sends one back up, Destroy
-- removes it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Guide = require(script.Parent.Guide)
local Layout = require(script.Parent.Parent.Layout)
local Notice = require(script.Parent.Notice)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Toasts = {}

function Toasts.new(props: Types.ToastsProps): Types.Toasts
	local root = props.Root
	local shown: { Types.Toast } = {}
	local widths: { [Types.Toast]: (most: number) -> number } = {}
	local fit: Types.Fit? = nil
	local max = props.Max
	local menu = false
	local guide = false

	local function place()
		local current = fit
		if not current then
			return
		end
		local _, _, capacity = Layout.Toasts(current, #shown, guide, menu)
		local limit = math.min(capacity, max or capacity)
		while #shown > limit do
			local oldest = table.remove(shown, 1) :: Types.Toast
			oldest:Destroy()
		end
		local positions, size, _, left = Layout.Toasts(current, #shown, guide, menu)
		for index, toast in shown do
			toast.Instance.Position = UDim2.fromOffset(positions[index].X, positions[index].Y)
			local wide = widths[toast](size.X)
			toast.Instance.Size = UDim2.fromOffset(if left then wide else size.X, size.Y)
		end
	end

	local function make(text: string, kind: Types.NoticeKind?): (Types.Toast, () -> ())
		local toastTrove = Trove.new()
		local notice = Notice.new("Toast", "Toast")
		toastTrove:Add(notice.Slot)
		local look = (Theme.Notice :: any)[kind or "Info"] or Theme.Notice.Info
		notice.Set(look.Icon, (Theme.Plates :: any)[look.Plate])
		local label = Primitives.Label("Key", Theme.Plates.Toast, "Toast")
		label.Name = "Label"
		label.TextWrapped = true
		label.LineHeight = 0.95 -- two lines on one plate
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Position = UDim2.fromOffset(notice.Left, 0)
		label.Size = UDim2.new(1, -notice.Left - Theme.Space.S, 1, 0)
		Primitives.Say(label, text)
		label.Parent = notice.Face

		local handle = {} :: Types.Toast
		handle.Instance = notice.Slot
		function handle.Leave(_self: Types.Toast)
			notice.Leave()
		end
		widths[handle] = function(most: number)
			-- One line, or two in smaller letters.
			local wide = notice.Extent(Primitives.Wide(text, Theme.Text.Key))
			Primitives.Size(label, if wide > most then Theme.Text.Small else Theme.Text.Key)
			local taken = math.min(wide, most)
			notice.Width(taken)
			return taken
		end
		function handle.Destroy(_self: Types.Toast)
			local index = table.find(shown, handle)
			if index then
				table.remove(shown, index)
			end
			widths[handle] = nil
			toastTrove:Destroy()
			if index then
				place()
			end
		end
		notice.Slot.Parent = root.Frame
		return handle, notice.Enter
	end

	-- Stack under the tutorial card while one shows.
	local unwatch = Guide.Watch(function(next: boolean)
		guide = next
		place()
	end)

	local toasts = {} :: Types.Toasts
	function toasts.SetMenu(_self: Types.Toasts, open: boolean)
		menu = open
		place()
	end
	function toasts.Show(_self: Types.Toasts, text: string, kind: Types.NoticeKind?): Types.Toast
		local handle, enter = make(text, kind)
		table.insert(shown, handle)
		place()
		enter()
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
