--!strict

-- Toasts: THE notification on a mounted screen, one at a time so the game stays in sight: a Notice as wide as its words
-- (up to two lines), coloured by what it says (Theme.Notice), that drops from the screen's top edge into Layout.Toast's
-- place. It never takes taps. The screen owns the timing: Leave sends one back up, Destroy removes it, and showing
-- another one replaces it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Layout = require(script.Parent.Parent.Layout)
local Notice = require(script.Parent.Notice)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Toasts = {}

function Toasts.new(props: Types.ToastsProps): Types.Toasts
	local root = props.Root
	local shown: Types.Toast? = nil
	local place: () -> () = function() end
	local menu = false

	local toasts = {} :: Types.Toasts
	function toasts.SetMenu(_self: Types.Toasts, open: boolean)
		menu = open
		place()
	end
	function toasts.Show(_self: Types.Toasts, text: string, kind: Types.NoticeKind?): Types.Toast
		if shown then
			shown:Destroy()
		end
		local trove = Trove.new()
		local notice = Notice.new("Toast", "Toast")
		trove:Add(notice.Slot)
		local look = (Theme.Notice :: any)[kind or "Info"] or Theme.Notice.Info
		notice.Set(look.Icon, (Theme.Plates :: any)[look.Plate])
		local label = Primitives.Label("Small", Theme.Plates.Toast, "Toast")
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
		function handle.Destroy(_self: Types.Toast)
			if shown == handle then
				shown = nil
				place = function() end
			end
			trove:Destroy()
		end
		shown = handle
		place = function()
			local at, size, left = Layout.Toast(root.Fit, menu)
			local wide = math.min(notice.Extent(Primitives.Wide(text, Theme.Text.Small)), size.X)
			notice.Width(wide)
			notice.Slot.Position = UDim2.fromOffset(at.X, at.Y)
			notice.Slot.Size = UDim2.fromOffset(if left then wide else size.X, size.Y)
		end
		place()
		notice.Slot.Parent = root.Frame
		notice.Enter()
		return handle
	end
	function toasts.Destroy(_self: Types.Toasts)
		if shown then
			shown:Destroy()
		end
	end
	root:OnFit(function()
		place()
	end)
	return toasts
end

return Toasts
