--!strict

-- The promo code field. The server checks the code and answers with the text to show (CodesService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Features.Codes.Packets)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

return function(context: Types.Context): Types.Page
	return {
		Name = "Codes",
		Menu = "Rewards",
		Tab = "Codes",
		Order = 4,
		Render = function(): { UI.RowProps }
			return {
				{
					Name = "Code",
					Icon = "Code",
					Title = "Promo code",
					Input = { Placeholder = "Enter a code" },
					Action = {
						Name = "Redeem",
						Text = "Redeem",
						Variant = "Primary",
						OnClick = function(code: string)
							context.Request(function()
								return Packets.RedeemCode:Fire(code)
							end, function(ok: boolean, message: any)
								return message, if ok then "Reward" else nil
							end)
						end,
					},
				},
			}
		end,
	}
end
