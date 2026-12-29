--!strict

return {
	Commands = {
		pet = function(player: Player, args: { string }, services: any): string
			local id = args[1]
			if not id then
				return "Usage: /pet <id from Features/Pets/Config>"
			end
			local ok, reason = services.PetService:Grant(player, id)
			return if ok then `Pet {id} collected` else `Pet {id} refused: {reason}`
		end,
	},
	Reset = function(player: Player, services: any): string
		services.PetService:Reset(player)
		return "pets"
	end,
}
