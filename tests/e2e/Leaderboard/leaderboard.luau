--@ scenario leaderboard
--@ fresh
--@ devices all
-- The global leaderboard (docs/features/leaderboard-and-notifications.md) on every device profile: the server
-- publishes the ranked list and the player's own rank; the player walks to the world board beside the spawn and
-- triggers its "View all" prompt (the menu's entry point), and the kit menu (Features/Leaderboard/Page.luau)
-- opens inside the safe area, clear of the touch Jump button, with the player's own rank and their row; the open
-- reaches the analytics module. In unpublished Studio the board holds this server's players only. Not yet run live.
--@ step Server board published
do
	local player = H.player()
	local raw = H.waitFor("Leaderboard attribute with the player", 30, function()
		local value = H.ReplicatedStorage:GetAttribute("Leaderboard")
		return type(value) == "string" and string.find(value, tostring(player.UserId), 1, true) and value
	end)
	local rank = H.waitFor("LeaderboardRank attribute", 15, function()
		local value = player:GetAttribute("LeaderboardRank")
		return type(value) == "number" and value >= 1 and value
	end)
	local board = game:GetService("HttpService"):JSONDecode(raw)
	for index, entry in board do
		H.check(type(entry.Rank) == "number", `board row {index} has no rank`)
		if index > 1 then
			H.check(entry.Value <= board[index - 1].Value, `board row {index} out of order`)
		end
	end
	return { rows = #board, rank = rank }
end
--@ step Client open from the board
do
	local player = H.player()
	H.ready()
	local gui = player.PlayerGui
	H.closeMenus()

	-- Walk to the board like a player (Humanoid:MoveTo), then trigger its prompt the way the prompt's button does.
	local board =
		H.check(game:GetService("CollectionService"):GetTagged("Leaderboard")[1], "no Leaderboard board")
	local prompt = H.waitFor("board prompt", 15, function()
		local found = board:FindFirstChild("OpenLeaderboard", true)
		return found and found:IsA("ProximityPrompt") and found
	end)
	local anchor = prompt.Parent
	local character = H.character()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local stand = (anchor.WorldCFrame * CFrame.new(0, 0, -4)).Position
	humanoid:MoveTo(Vector3.new(stand.X, character.HumanoidRootPart.Position.Y, stand.Z))
	H.waitFor("player in reach of the board prompt", 20, function()
		return (character.HumanoidRootPart.Position - anchor.WorldPosition).Magnitude
			< prompt.MaxActivationDistance - 1
	end)
	task.wait(0.5) -- the prompt shows once the player is in reach
	prompt:InputHoldBegin()
	task.wait(0.1)
	prompt:InputHoldEnd()
	local menu = H.waitFor("Leaderboard menu open", 10, function()
		local found = gui:FindFirstChild("Leaderboard")
		return found and found:IsA("ScreenGui") and found.Enabled and found
	end)

	task.wait(0.5) -- the open pop settles
	-- Readable rows, the player's own rank first and their row on the board.
	local panel = H.checkMenu(menu)
	local kitScale = menu:FindFirstChild("KitScale", true)
	local scale = if kitScale and kitScale:IsA("UIScale") then kitScale.Scale else 1
	local selfRow = H.check(panel:FindFirstChild("SelfRow", true), "no SelfRow")
	local selfTitle = selfRow:FindFirstChild("Title", true).Text
	local rank = player:GetAttribute("LeaderboardRank")
	H.check(selfTitle == `YOU ARE #{rank}`, `SelfRow reads "{selfTitle}", rank {rank}`)
	local mine = nil
	for _, row in panel:GetDescendants() do
		if string.match(row.Name, "^Rank%d+$") then
			local title = row:FindFirstChild("Title", true)
			H.check(title.TextSize * scale >= 14, `{row.Name} text renders under 14 px`)
			if string.find(title.Text, string.upper(player.Name), 1, true) then
				mine = title.Text
			end
		end
	end
	H.check(
		mine and string.find(mine, `#{rank} `, 1, true),
		`the player's row is missing or misranked ({mine})`
	)
	return { device = H.device and H.device.name, self = selfTitle, row = mine }
end
--@ capture leaderboard
--@ step Server screen reported
do
	H.waitFor("[Analytics] screen Leaderboard", 15, function()
		return string.find(H.log(), "[Analytics] screen Leaderboard", 1, true)
	end)
	return "screen Leaderboard reported through TelemetryService"
end
--@ step Client close
do
	H.closeMenu("Leaderboard")
	return "closed with its Close key"
end
