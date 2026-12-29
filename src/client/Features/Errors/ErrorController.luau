--!strict

-- Forwards client script errors to ErrorReportService, each distinct message once a minute. Keyed without numbers so
-- a looping error with a changing value counts once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ScriptContext = game:GetService("ScriptContext")
local Packets = require(ReplicatedStorage.Features.Errors.Packets)
local Trove = require(ReplicatedStorage.Packages.Trove)

local WINDOW, MAX_MESSAGES = 60, 100

local ErrorController = { Name = "ErrorController", Dependencies = {} }
local trove = Trove.new()
local reported: { [string]: number } = {}
local count = 0

function ErrorController.Init(_self: any, _controllers: { [string]: any }) end

function ErrorController.Start(_self: any)
	trove:Connect(ScriptContext.Error, function(message: string)
		local key = string.gsub(message, "%d+", "#")
		local last = reported[key]
		if last and os.clock() - last < WINDOW then
			return
		end
		if not last then
			count += 1
			if count > MAX_MESSAGES then
				table.clear(reported)
				count = 1
			end
		end
		reported[key] = os.clock()
		Packets.ReportError:Fire(string.sub(message, 1, 200))
	end)
end

function ErrorController.Destroy(_self: any)
	trove:Clean()
end

return ErrorController
