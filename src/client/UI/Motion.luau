--!strict

-- Kit motion: press feedback, pops and opens, timed from Theme.Motion. With reduce motion every change lands
-- on its end value at once. SettingsController is the one writer of the policy (UI.Motion.SetReduced).
local TweenService = game:GetService("TweenService")
local Primitives = require(script.Parent.Primitives)
local Theme = require(script.Parent.Theme)

local Motion = {}
local reduced = false

function Motion.SetReduced(value: boolean)
	reduced = value
end

function Motion.IsReduced(): boolean
	return reduced
end

-- Tweens to a goal (Quad out, no overshoot), or sets it at once under reduce motion.
function Motion.Tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	if reduced then
		for property, value in goal do
			(object :: any)[property] = value
		end
		return
	end
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(object, info, goal):Play()
end

-- A press eases `scale` to Theme.Look.PressScale and back; `onPress(true/false)` repaints the face.
function Motion.Press(trove: any, button: GuiButton, scale: UIScale, onPress: (boolean) -> ())
	local timing = Theme.Motion
	local function press()
		onPress(true)
		Motion.Tween(scale, timing.Press, { Scale = Theme.Look.PressScale })
	end
	local function release()
		onPress(false)
		Motion.Tween(scale, timing.Release, { Scale = 1 })
	end
	Primitives.On(trove, button, "MouseButton1Down", press)
	Primitives.On(trove, button, "MouseButton1Up", release)
	Primitives.On(trove, button, "MouseLeave", release)
end

-- Eases a scale up to 1 from `from` (Theme.Motion.PopFrom by default).
function Motion.Pop(scale: UIScale, from: number?)
	scale.Scale = from or Theme.Motion.PopFrom
	Motion.Tween(scale, Theme.Motion.Pop, { Scale = 1 }, Enum.EasingStyle.Quint)
end

return Motion
