--!strict

-- Community rewards: the group reward, friend invites (friends in the server boost coin pickups), a favorite key and
-- Roblox Premium. The favorite prompt only opens on a tap: Roblox cannot tell whether the game is already a favorite,
-- so an automatic prompt nags.
local AvatarEditorService = game:GetService("AvatarEditorService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local Config = require(ReplicatedStorage.Features.Community.Config)
local Packets = require(ReplicatedStorage.Features.Community.Packets)
local Locale = require(ReplicatedStorage.Utils.Locale)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

return function(context: Types.Context): Types.Page
	local player = Players.LocalPlayer

	local function claimGroup()
		context.Request(function()
			return Packets.ClaimGroupReward:Fire()
		end, function(ok: boolean, message: any)
			return message, if ok then "Reward" else nil
		end)
	end
	local function invite()
		context.Click()
		task.spawn(function()
			local ok, canInvite = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
			if
				not ok
				or not canInvite
				or not pcall(SocialService.PromptGameInvite, SocialService, player)
			then
				context.Notify("Invites are not available right now.")
			end
		end)
	end
	local function favorite()
		context.Click()
		if game.PlaceId == 0 then
			context.Notify("Publish the game to enable favorites.")
			return
		end
		pcall(
			AvatarEditorService.PromptSetFavorite,
			AvatarEditorService,
			game.PlaceId,
			Enum.AvatarItemType.Asset,
			true
		)
	end
	local function premium()
		context.Click()
		pcall(MarketplaceService.PromptPremiumPurchase, MarketplaceService, player)
	end

	return {
		Name = "Community",
		Menu = "Rewards",
		Tab = "Codes",
		Order = 5,
		Render = function(): { UI.RowProps }
			local rows: { UI.RowProps } = {}
			if Config.GroupId ~= 0 then
				table.insert(
					rows,
					{
						Name = "Group",
						Icon = "Gift",
						Title = "Join our group",
						Text = `{Config.GroupReward} coins, once`,
						Action = { Name = "Claim", Text = "Claim", Variant = "Primary", OnClick = claimGroup },
					} :: UI.RowProps
				)
			end
			local count = player:GetAttribute("FriendsInServer")
			local friends = math.min(if type(count) == "number" then count else 0, Config.MaxFriends)
			local bonus = math.round(friends * Config.FriendBonus * 100)
			table.insert(
				rows,
				{
					Name = "Invite",
					Icon = "Coin",
					Title = "Play with friends",
					Text = Locale.Format(
						nil,
						"FriendsBonus",
						{ friends, bonus },
						"Friends here: {1} (+{2}% coins)"
					),
					Action = { Name = "Invite", Text = "Invite", Variant = "Blue", OnClick = invite },
				} :: UI.RowProps
			)
			table.insert(
				rows,
				{
					Name = "Favorite",
					Icon = "Star",
					Title = "Like the game?",
					Text = "Find it again in your favorites",
					Action = { Name = "Favorite", Text = "Favorite", Variant = "Pink", OnClick = favorite },
				} :: UI.RowProps
			)
			-- Premium members get GameConfig.PremiumBonus on coins (Components/Coin); others can subscribe here.
			local active = player.MembershipType == Enum.MembershipType.Premium
			table.insert(
				rows,
				{
					Name = "Premium",
					Icon = "Star",
					Title = "Roblox Premium",
					Text = `+{math.round(GameConfig.PremiumBonus * 100)}% coins`,
					Action = {
						Name = "Premium",
						Text = if active then "Active" else "Get",
						Variant = if active then "Secondary" else "Primary",
						Enabled = not active,
						OnClick = premium,
					},
				} :: UI.RowProps
			)
			return rows
		end,
	}
end
