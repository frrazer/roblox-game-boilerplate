--!strict

return {
	Commands = {
		pass = function(player: Player, args: { string }, services: any): string
			local name = args[1]
			if not name then
				return "Usage: /pass <Name from Monetization.GamePasses>"
			end
			local owned = not services.GamePassService:Owns(player, name)
			services.GamePassService:SetOwnedForTesting(player, name, owned)
			return `Pass {name} {if owned then "granted" else "removed"} (testing only)`
		end,
	},
}
