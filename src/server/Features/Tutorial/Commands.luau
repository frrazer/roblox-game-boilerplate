--!strict

return {
	Reset = function(player: Player, services: any): string
		services.DataService:Set(player, { "Tutorial" }, {})
		return "tutorial"
	end,
}
