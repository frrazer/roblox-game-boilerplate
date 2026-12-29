--!strict

local PlayerData = require(script.Parent.Parent.Parent.Data.PlayerData)

return {
	Template = { Daily = { LastClaimDay = 0, Streak = 0 } },
	Validate = function(data: any): boolean
		local daily = data.Daily
		if daily == nil then
			return true
		end
		return type(daily) == "table"
			and (daily.LastClaimDay == nil or PlayerData.IsNatural(daily.LastClaimDay))
			and (daily.Streak == nil or PlayerData.IsNatural(daily.Streak))
	end,
}
