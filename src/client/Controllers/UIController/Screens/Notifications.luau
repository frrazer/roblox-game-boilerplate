--!strict

-- Short notifications on the kit's Toasts (docs/design-system.md): at the top, one at a time so they never hide the game;
-- those that come together follow each other, faster. Any system calls UIController:Notify(text, kind?), pages call
-- context.Notify(text, kind?), services call NotificationService:Send(player, text, kind?). Kinds: Theme.Notice.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Types)

local DURATION = 3
local HURRIED = 1.4 -- when others wait
local MAX_WAITING = 3 -- past that the oldest is dropped

return function(context: Types.Context): Types.Screen
	local trove = Trove.new()
	local root = trove:Add(UI.Mount("Notifications", UI.Theme.Layer.Toast))
	local toasts = trove:Add(UI.Toasts.new({ Root = root }))
	local controller = context.Controllers.UIController
	trove:Connect(controller.ModalChanged, function(menuOpen: boolean)
		toasts:SetMenu(menuOpen)
	end)

	local waiting: { { Text: string, Kind: UI.NoticeKind? } } = {}
	local toast: UI.Toast? = nil
	local since = 0
	-- The one live timer: until the toast leaves, then (`leaving`) until it is gone.
	local timer: thread? = nil
	local leaving = false

	local advance: () -> ()
	local function leave()
		leaving = true
		if toast then
			toast:Leave()
		end
		timer = task.delay(UI.Theme.Motion.Drop, advance)
	end
	function advance()
		timer, leaving = nil, false
		if toast then
			toast:Destroy()
			toast = nil
		end
		local next = table.remove(waiting, 1)
		if next then
			toast = toasts:Show(next.Text, next.Kind)
			since = os.clock()
			timer = task.delay(if #waiting > 0 then HURRIED else DURATION, leave)
		end
	end
	trove:Connect(controller.Notified, function(text: string, kind: UI.NoticeKind?)
		table.insert(waiting, { Text = text, Kind = kind })
		if #waiting > MAX_WAITING then
			table.remove(waiting, 1)
		end
		if not timer then
			advance()
		elseif not leaving then
			task.cancel(timer)
			timer = task.delay(math.max(0, since + HURRIED - os.clock()), leave)
		end
	end)

	return {
		Destroy = function()
			if timer then
				task.cancel(timer)
			end
			trove:Destroy()
		end,
	}
end
