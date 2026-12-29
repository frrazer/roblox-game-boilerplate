--!strict

-- Short toasts on the kit's Toasts stack (docs/design-system.md): at the top, clear of the touch
-- controls, the HUD keys and the coin counter. Any system calls UIController:Notify(text, kind?), pages call
-- context.Notify(text, kind?), services call NotificationService:Send(player, text, kind?). Kinds: Theme.Notice.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Types)

local DURATION = 3
local MAX_VISIBLE = 3

return function(context: Types.Context): Types.Screen
	local trove = Trove.new()
	local root = trove:Add(UI.Mount("Notifications", UI.Theme.Layer.Toast))
	local toasts = trove:Add(UI.Toasts.new({ Root = root, Max = MAX_VISIBLE }))
	local controller = context.Controllers.UIController
	trove:Connect(controller.ModalChanged, function(menuOpen: boolean)
		toasts:SetMenu(menuOpen)
	end)
	-- Live timers only; each removes itself, so nothing accumulates (unlike trove:Add per toast).
	local timers: { [thread]: true } = {}
	trove:Connect(controller.Notified, function(text: string, kind: UI.NoticeKind?)
		local toast = toasts:Show(text, kind)
		local timer: thread
		timer = task.delay(DURATION, function()
			toast:Leave()
			task.wait(UI.Theme.Motion.Drop)
			timers[timer] = nil
			toast:Destroy()
		end)
		timers[timer] = true
	end)

	return {
		Destroy = function()
			for timer in timers do
				task.cancel(timer)
			end
			table.clear(timers)
			trove:Destroy()
		end,
	}
end
