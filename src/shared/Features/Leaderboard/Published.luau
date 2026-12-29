--!strict

-- The ranked list LeaderboardService publishes to every client (ReplicatedStorage attribute "Leaderboard", JSON), read
-- by the world board and the menu page.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Entry = { UserId: number, Name: string, Value: number, Rank: number } -- tied players share a Rank

local Published = { Attribute = "Leaderboard" }

function Published.Read(): { Entry }
	local raw = ReplicatedStorage:GetAttribute(Published.Attribute)
	if type(raw) ~= "string" then
		return {}
	end
	return HttpService:JSONDecode(raw)
end

return Published
