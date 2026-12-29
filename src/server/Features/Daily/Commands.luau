--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Day = require(ReplicatedStorage.Utils.Day)

return {
	Commands = {
		-- Pretends the last claim was yesterday, so the streak continues.
		daily = function(player: Player, _args: { string }, services: any): string
			local yesterday = Day.Today(os.time()) - 1
			return if services.DataService:Set(player, { "Daily", "LastClaimDay" }, yesterday)
				then "Daily reward claimable again"
				else "Data not loaded"
		end,
	},
	Reset = function(player: Player, services: any): string
		services.DataService:Set(player, { "Daily" }, { LastClaimDay = 0, Streak = 0 })
		return "daily streak"
	end,
}
