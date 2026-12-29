--!nocheck
-- Every menu this game has, headless: the real UIController builds each Config/Menus entry from the feature pages, and
-- every tab renders, follows the kit and survives a tap on each of its keys. Names no feature: a new page is covered
-- the day it is added, and a removed one leaves nothing to edit.
local Client = require("./lib/client")
local PlayerData = require("./lib/player-data")

local client = Client.new()
local Theme = client.Theme
local controller = client.Start(nil)
local gui = client.PlayerGui
local hud = assert(gui:FindFirstChild("Hud"), "no Hud")
local menus = client.Load("src/shared/Config/Menus")

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end
local function named(root, name)
	return root:FindFirstChild(name, true)
end
local function buttons(root)
	local list = {}
	for _, object in root:GetDescendants() do
		if object:IsA("GuiButton") then
			table.insert(list, object)
		end
	end
	return list
end

-- Every key and row stands before the player's data arrives, and nothing opens by itself.
local dock = string.split(hud:GetAttribute("DockKeys"), ",")
local present = {}
for _, spec in menus do
	if gui:FindFirstChild(spec.Name) then
		table.insert(present, spec)
		assert(
			(spec.Key ~= nil) == (table.find(dock, `{spec.Name}Button`) ~= nil),
			`{spec.Name}: its HUD key does not match Config/Menus`
		)
		controller:Open(spec.Name)
		client.Flush()
		controller:Close(spec.Name)
	end
end
assert(not controller:IsModalOpen())

client.Data = deepCopy(PlayerData.Template)
client.Data.Cash = 40
client.Changed()
assert(hud:FindFirstChild("Cash", true).Text == "40", "the counter does not follow Cash")
for _, spec in menus do
	controller:Close(spec.Name) -- one may have opened by itself (AutoOpen)
end

local taps = 0
for _, spec in present do
	local screen = gui[spec.Name]
	if spec.Key then
		client.Tap(named(hud, `{spec.Name}Button`))
	else
		controller:Open(spec.Name)
		client.Flush()
	end
	assert(controller:IsOpen(spec.Name) and screen.Enabled, `{spec.Name} does not open`)
	assert(named(screen, "Title").Text == string.upper(spec.Title))
	local tabs = {}
	for _, object in named(screen, "Tabs"):GetChildren() do
		if object:IsA("GuiButton") then
			table.insert(tabs, object)
		end
	end
	assert(#tabs ~= 1, `{spec.Name} shows a lone tab`)
	for index = 1, math.max(1, #tabs) do
		if tabs[index] then
			client.Tap(tabs[index])
		end
		local body = named(screen, "Body")
		assert(
			#body:GetChildren() > 1 or named(body, "Empty").Text ~= "",
			`{spec.Name} tab {index} shows nothing`
		)
		Client.Audit(screen, Theme)
		-- A redraw keeps the instances (typed text).
		local first = body:GetChildren()
		client.Changed()
		assert(
			#first == #body:GetChildren() and first[#first].Parent == body,
			`{spec.Name} rebuilt its content`
		)
		-- No server answer: every key ends in an error toast or does nothing, never an error.
		for _, button in buttons(named(screen, "Panel")) do
			if
				button.Parent
				and button.Active
				and button.Name ~= "Close"
				and button.Name ~= "OpenShop"
				and not string.match(button.Name, "^Tab_")
			then
				client.Tap(button)
				taps += 1
			end
		end
	end
	client.Tap(named(screen, "Close"))
	assert(not controller:IsModalOpen() and not screen.Enabled, `{spec.Name} does not close`)
end

-- One menu at a time.
if #present > 1 then
	controller:Open(present[1].Name)
	controller:Open(present[2].Name)
	assert(not controller:IsOpen(present[1].Name) and not gui[present[1].Name].Enabled)
	assert(controller:IsOpen(present[2].Name))
end
controller:Open("NoSuchMenu")
controller:Destroy()
assert(#gui:GetChildren() == 0, "Destroy leaves screens behind")

print(`PASS menus: {#present} menus built from their pages, every tab audited, {taps} keys tapped`)
return true
