--@ scenario leaderboard
--@ fresh
--@ devices all
-- The global leaderboard (docs/features/leaderboard-and-notifications.md) on every device profile: the server
-- publishes the ranked list and the player's own rank; the player walks to the world board beside the spawn and
-- triggers its "View all" prompt (the menu's entry point), and the kit menu (Screens/Leaderboard.luau on UI.Shell)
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
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	H.waitFor("loading screen gone", 15, function()
		return player.PlayerGui:FindFirstChild("Loading") == nil
	end)
	if H.device and H.device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	end
	local gui = player.PlayerGui
	task.wait(1) -- the daily reward window's open tween settles
	local daily = gui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		local close = daily:FindFirstChild("Close", true)
		if close then
			H.tap(close)
			H.waitFor("daily reward window closed", 5, function()
				return not daily.Enabled
			end)
		end
	end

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

	-- The menu holds on this device: the kit panel inside the safe area and clear of the touch Jump button, the close
	-- key a thumb target, readable rows, the player's own rank first and their row on the board.
	H.check(menu.ScreenInsets ~= Enum.ScreenInsets.None, "Leaderboard ignores the safe area")
	local area = { at = menu.AbsolutePosition, size = menu.AbsoluteSize }
	local function inside(object, box)
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		return at.X >= box.at.X - 0.5
			and at.Y >= box.at.Y - 0.5
			and at.X + size.X <= box.at.X + box.size.X + 0.5
			and at.Y + size.Y <= box.at.Y + box.size.Y + 0.5
	end
	local function overlaps(a, b)
		local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
		return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
	end
	local panel = H.check(menu:FindFirstChild("Panel", true), "Leaderboard has no kit Shell panel")
	H.check(inside(panel, area), "Leaderboard panel leaves the safe area")
	local jump = H.touchJump()
	if jump then
		H.check(not overlaps(panel, jump), "Leaderboard panel under the touch Jump button")
	end
	local close = H.check(panel:FindFirstChild("Close", true), "Leaderboard has no Close key")
	H.check(
		close.AbsoluteSize.X >= 44 and close.AbsoluteSize.Y >= 44,
		"Leaderboard Close key under a thumb target"
	)
	local kitScale = menu:FindFirstChild("KitScale", true)
	local scale = if kitScale and kitScale:IsA("UIScale") then kitScale.Scale else 1
	local selfRow = H.check(panel:FindFirstChild("SelfRow", true), "no SelfRow")
	local selfTitle = selfRow:FindFirstChild("Title").Text
	local rank = player:GetAttribute("LeaderboardRank")
	H.check(selfTitle == `You are #{rank}`, `SelfRow reads "{selfTitle}", rank {rank}`)
	local mine = nil
	for _, row in panel:GetDescendants() do
		if string.match(row.Name, "^Rank%d+$") then
			local title = row:FindFirstChild("Title")
			H.check(title.TextSize * scale >= 14, `{row.Name} text renders under 14 px`)
			if string.find(title.Text, player.Name, 1, true) then
				mine = title.Text
			end
		end
	end
	H.check(
		mine and string.find(mine, `#{rank} `, 1, true),
		`the player's row is missing or misranked ({mine})`
	)
	task.wait(0.5) -- the open pop settles before the capture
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
	local gui = H.player().PlayerGui
	local menu = gui.Leaderboard
	local close = menu:FindFirstChild("Close", true)
	local inset = game:GetService("GuiService"):GetGuiInset()
	local at, size = close.AbsolutePosition, close.AbsoluteSize
	local input = game:GetService("VirtualInputManager")
	input:SendMouseButtonEvent(at.X + size.X / 2 + inset.X, at.Y + size.Y / 2 + inset.Y, 0, true, game, 0)
	task.wait(0.05)
	input:SendMouseButtonEvent(at.X + size.X / 2 + inset.X, at.Y + size.Y / 2 + inset.Y, 0, false, game, 0)
	H.waitFor("Leaderboard menu closed", 5, function()
		return not menu.Enabled
	end)
	return "closed with its Close key"
end
