--!strict

-- Short toasts on the kit's Toasts stack (docs/design-system.md): never under the touch Jump button or thumbstick, the
-- HUD keys or the coin counter. Any system calls UIController:Notify(text), pages call context.Notify(text), services
-- call NotificationService:Send(player, text).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Types)

local DURATION = 3
local MAX_VISIBLE = 4

return function(context: Types.Context): Types.Screen
	local trove = Trove.new()
	local root = trove:Add(UI.Mount("Notifications", UI.Theme.Layer.Toast))
	local toasts = trove:Add(UI.Toasts.new({ Root = root, Max = MAX_VISIBLE }))
	local controller = context.Controllers.UIController
	trove:Connect(controller.ModalChanged, function(menuOpen: boolean)
		toasts:SetMax(if menuOpen then 1 else MAX_VISIBLE)
	end)
	-- Live timers only; each removes itself, so nothing accumulates (unlike trove:Add per toast).
	local timers: { [thread]: true } = {}
	trove:Connect(controller.Notified, function(text: string)
		local toast = toasts:Show(text)
		local timer: thread
		timer = task.delay(DURATION, function()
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
