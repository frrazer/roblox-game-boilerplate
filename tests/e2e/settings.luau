--@ scenario settings
--@ fresh
--@ devices all
--@ leaves
-- The Settings menu (Screens/Settings.luau on the kit Shell) on every device profile, and its values surviving a
-- rejoin. Each device run is its own Play session (the runner restarts Play per profile, phone, android, tablet,
-- pc), and each run ends by kicking the player so the profile is released and saved: the next run's join is a
-- rejoin. A run opens Settings with the Hud key (a tap, like a player), checks the menu holds on the device and that
-- the open reached the analytics module (`[Analytics] screen Settings`), checks the values it joined with against
-- the ones the previous device run saved, then sets this device's own values and captures the menu.
-- With Studio's mock data (no API access: "DataStores unavailable ... using mock data") nothing survives a Play;
-- the rejoin check then expects the defaults and the step's value says "rejoin not verified (mock data)".
-- Run the whole scenario (`--only settings`): a device run reads what the one before it saved. Not yet run live.
--@ step Server data mode
do
	local player = H.player()
	-- LeaderstatsService adds leaderstats on DataService.PlayerLoaded; the mock warning prints before any load.
	H.waitFor("player data loaded (leaderstats)", 30, function()
		return player:FindFirstChild("leaderstats")
	end)
	local mock = string.find(H.log(), "using mock data", 1, true) ~= nil
	-- Read by the client steps (a player attribute replicates); test state only, never game data.
	player:SetAttribute("QA_SettingsMock", mock)
	return if mock then "mock data: values reset every Play" else "DataStore data: values persist"
end
--@ step Client open settings
do
	-- What each device run saves; the next run must join with it. Volumes are LEVELS of Screens/Settings.luau.
	local ORDER = { "phone", "android", "tablet", "pc" }
	local SAVE = {
		phone = { Music = "25%", Graphics = "Low" },
		android = { Music = "75%", Graphics = "High" },
		tablet = { Music = "Off", Graphics = "Low" },
		pc = { Music = "100%", Graphics = "High" },
	}
	local DEFAULT = { Music = "50%", Graphics = "High" } -- PlayerData.Template.Settings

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
	task.wait(1) -- the daily reward window's open tween settles
	local gui = player.PlayerGui
	-- The daily reward window opens by itself on boot and its scrim covers the Hud: close it first, as a player would.
	local daily = gui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		H.tap(H.check(daily:FindFirstChild("Close", true), "daily reward window has no Close key"))
		H.waitFor("daily reward window closed", 5, function()
			return not daily.Enabled
		end)
	end
	local key = H.check(gui.Hud:FindFirstChild("SettingsButton", true), "Hud SettingsButton missing")
	H.tap(key)
	local menu = H.waitFor("Settings menu open", 10, function()
		local found = gui:FindFirstChild("Settings")
		return found and found:IsA("ScreenGui") and found.Enabled and found
	end)

	-- The menu holds on this device: the panel inside the safe area, every row key a thumb target on the panel and
	-- clear of the touch controls.
	H.check(menu.ScreenInsets ~= Enum.ScreenInsets.None, "Settings ignores the safe area")
	local area = { at = menu.AbsolutePosition, size = menu.AbsoluteSize }
	local function within(object, box)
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
	local panel = H.check(menu:FindFirstChild("Panel", true), "Settings has no kit Shell panel")
	H.check(within(panel, area), "Settings panel leaves the safe area")
	local panelBox = { at = panel.AbsolutePosition, size = panel.AbsoluteSize }
	local controls = H.touchControls()
	local close = H.check(panel:FindFirstChild("Close", true), "Settings has no Close key")
	local joined = {}
	for _, name in { "Music", "Effects", "Graphics", "Motion" } do
		local row = H.check(panel:FindFirstChild(name, true), `Settings row {name} missing`)
		local change = H.check(row:FindFirstChild("Change", true), `{name} row has no Change key`)
		local size = change.AbsoluteSize
		H.check(size.X >= 44 and size.Y >= 44, `{name} key is {size.X} x {size.Y} px, under a thumb target`)
		H.check(within(change, panelBox), `{name} key leaves the panel`)
		for _, control in controls do
			H.check(not overlaps(change, control), `{name} key under the touch {control.Name}`)
		end
		local label = H.waitFor(`{name} value shown`, 10, function()
			local text = change:FindFirstChild("Label", true)
			return text and text.Text ~= "..." and text.Text ~= "" and text
		end)
		joined[name] = label.Text
	end
	H.check(
		close.AbsoluteSize.X >= 44 and close.AbsoluteSize.Y >= 44,
		"Settings Close key under a thumb target"
	)

	-- The rejoin: the values this session joined with are the ones the previous device run saved.
	local profile = H.device and H.device.profile
	local index = profile and table.find(ORDER, profile)
	local mock = player:GetAttribute("QA_SettingsMock")
	local rejoin = "first device run: nothing to compare"
	if index and index > 1 then
		local expected = if mock then DEFAULT else SAVE[ORDER[index - 1]]
		for name, value in expected do
			H.check(
				joined[name] == value,
				`{name} joined as {joined[name]}, expected {value} (saved by the last run)`
			)
		end
		rejoin = if mock
			then "rejoin not verified (mock data): joined with the defaults"
			else `rejoin verified: joined with {ORDER[index - 1]}'s values`
	end
	return { device = H.device and H.device.name, joined = joined, rejoin = rejoin }
end
--@ step Server screen reported
do
	H.waitFor("[Analytics] screen Settings", 15, function()
		return string.find(H.log(), "[Analytics] screen Settings", 1, true)
	end)
	return "screen Settings reported through TelemetryService"
end
--@ step Client change settings
do
	local SAVE = {
		phone = { Music = "25%", Graphics = "Low" },
		android = { Music = "75%", Graphics = "High" },
		tablet = { Music = "Off", Graphics = "Low" },
		pc = { Music = "100%", Graphics = "High" },
	}
	local profile = H.device and H.device.profile or "pc"
	local wanted = SAVE[profile]
	local gui = H.player().PlayerGui
	-- Tap a row's key until it shows the wanted word. The word only changes once the server stored the value and
	-- the replica sent it back, so each step waits for it (and stays under SetSetting's rate limit).
	local function set(name, word)
		local change = gui.Settings:FindFirstChild(name, true):FindFirstChild("Change", true)
		local label = change:FindFirstChild("Label", true)
		for _ = 1, 6 do
			if label.Text == word then
				return
			end
			local before = label.Text
			H.tap(change)
			H.waitFor(`{name} changed from {before}`, 5, function()
				return label.Text ~= before
			end)
		end
		H.check(label.Text == word, `{name} never reached {word} (shows {label.Text})`)
	end
	set("Music", wanted.Music)
	set("Graphics", wanted.Graphics)
	-- Graphics is applied on this client by SettingsController: Low turns global shadows off.
	local shadows = game:GetService("Lighting").GlobalShadows
	if wanted.Graphics == "Low" then
		H.check(shadows == false, "Graphics Low left global shadows on")
	end
	task.wait(0.5) -- the key's press tween settles before the capture
	return { device = H.device and H.device.name, saved = wanted, globalShadows = shadows }
end
--@ capture settings
--@ step Server leave and save
do
	-- The real leave path: PlayerRemoving releases the profile, which saves it. `--@ leaves` stops Play next.
	local player = H.player()
	player:Kick("settings scenario: rejoin on the next device run")
	H.waitFor("[Analytics] session end", 15, function()
		return string.find(H.log(), "[Analytics] session end", 1, true)
	end)
	task.wait(2) -- the release's save is under way before the runner stops Play
	return "player left; profile released"
end
