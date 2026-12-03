-- Prepended to every scenario step by scripts/studio-test.mjs (not a scenario). Runs in plugin context inside
-- the step's datamodel; game modules required here are fresh copies, so only require pure config/rules.
local H = {}
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
H.Players, H.RunService, H.ReplicatedStorage = Players, RunService, ReplicatedStorage

function H.check(condition, message)
	if not condition then
		error(message, 2)
	end
	return condition
end

function H.waitFor(label, timeout, fn)
	local started = os.clock()
	local last
	while os.clock() - started < timeout do
		local ok, value = pcall(fn)
		if ok and value then
			return value
		end
		last = value
		task.wait(0.1)
	end
	error(`timeout after {timeout}s: {label} (last: {tostring(last)})`, 2)
end

-- True when the GuiObject and every GuiObject ancestor are Visible.
function H.shown(object)
	while object and object:IsA("GuiObject") do
		if not object.Visible then
			return false
		end
		object = object.Parent
	end
	return true
end

function H.isClient()
	return Players.LocalPlayer ~= nil
end

function H.player()
	if H.isClient() then
		return Players.LocalPlayer
	end
	return H.waitFor("a player", 30, function()
		return Players:GetPlayers()[1]
	end)
end

function H.character()
	local player = H.player()
	return H.waitFor("character", 30, function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		return humanoid and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") and character
	end)
end

-- Every console line of this datamodel so far, joined with newlines.
function H.log()
	local text = {}
	for _, entry in game:GetService("LogService"):GetLogHistory() do
		table.insert(text, entry.message)
	end
	return table.concat(text, "\n")
end

function H.config(name)
	return require(ReplicatedStorage.Config[name])
end

-- Client: hold the camera at a CFrame for captures. Never change CameraType: Studio's assistant resets it after
-- every execute_luau. A render step after the camera scripts overrides the CFrame instead.
function H.holdCamera(cframe)
	RunService:UnbindFromRenderStep("QA_Camera")
	RunService:BindToRenderStep("QA_Camera", Enum.RenderPriority.Camera.Value + 1, function()
		workspace.CurrentCamera.CFrame = cframe
	end)
	task.wait()
end

function H.releaseCamera()
	RunService:UnbindFromRenderStep("QA_Camera")
end
