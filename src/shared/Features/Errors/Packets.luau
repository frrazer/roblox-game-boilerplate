--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- Client script errors for ErrorReportService; the limit keeps a looping error from flooding.
	ReportError = Packet("ReportError", Packet.String):RateLimit(3, 10),
}
