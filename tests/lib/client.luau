--!nocheck
-- A headless client for UI suites: the real kit, UIController and pages built into detached Lune instances. Events are
-- recorded in Handlers (Lune instances have no signals), packets in Sent, and screens measure as Fit.
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local H = require("./harness")
local Tree = require("./tree")

local Vector2 = roblox.Vector2
local Client = {}

function Client.new()
	local client = {
		Handlers = {},
		Sent = {},
		Replies = {},
		Toasts = {},
		Sounds = {},
		Delayed = {},
		Now = 86400 * 20000,
	}
	local deferred = {}

	local function start(callback, ...)
		local thread = coroutine.create(callback)
		local ok, problem = coroutine.resume(thread, ...)
		assert(ok, problem)
		return thread
	end
	local task = {
		spawn = start,
		defer = function(callback, ...)
			local arguments = { ... }
			local thread = coroutine.create(function()
				callback(table.unpack(arguments))
			end)
			table.insert(deferred, thread)
			return thread
		end,
		-- Recorded, never run: a test calls it when its time has come.
		delay = function(seconds, callback)
			table.insert(client.Delayed, { Seconds = seconds, Callback = callback })
			return coroutine.create(function() end)
		end,
		wait = coroutine.yield, -- a loop runs its first turn only
		cancel = function(thread)
			pcall(coroutine.close, thread)
		end,
	}
	-- Runs what task.defer queued (UIController's redraw).
	function client.Flush()
		while #deferred > 0 do
			local thread = table.remove(deferred, 1)
			if coroutine.status(thread) == "suspended" then
				local ok, problem = coroutine.resume(thread)
				assert(ok, problem)
			end
		end
	end

	local player = H.player()
	player.AttributeChanged = H.signal()
	player.MembershipType = roblox.Enum.MembershipType.None
	player.GetAttributeChangedSignal = H.signal
	client.Player = player
	client.PlayerGui = roblox.Instance.new("Folder")
	function player.WaitForChild()
		return client.PlayerGui
	end

	-- The Packet library: every packet records its fires and answers with client.Replies[name].
	local function packet(name)
		local self = { OnClientEvent = H.signal() }
		function self.Response()
			return self
		end
		function self.RateLimit()
			return self
		end
		function self.Fire(_self, ...)
			table.insert(client.Sent, { Name = name, Args = { ... } })
			return table.unpack(client.Replies[name] or {})
		end
		return self
	end
	local library = setmetatable({}, {
		__call = function(_, name)
			return packet(name)
		end,
		__index = function(_, kind)
			return kind
		end,
	})

	local modules = { ["src/shared/Packet"] = library, ["stub/Signal"] = { new = H.signal } }
	local services = {
		Players = { LocalPlayer = player },
		UserInputService = { TouchEnabled = false },
		GuiService = { TouchControlsEnabled = true },
		StarterGui = {
			GetCoreGuiEnabled = function()
				return true
			end,
			SetCoreGuiEnabled = function() end,
		},
		RunService = { Heartbeat = H.signal() },
		CollectionService = {
			GetTagged = function()
				return {}
			end,
		},
		HttpService = {
			JSONDecode = function(_self, text)
				return serde.decode("json", text)
			end,
		},
		TweenService = {
			Create = function(_self, object, _info, goal)
				return {
					Play = function()
						for property, value in goal do
							object[property] = value
						end
					end,
				}
			end,
		},
		MarketplaceService = H.spy(),
		ContentProvider = H.spy(),
		SocialService = H.spy(),
		AvatarEditorService = H.spy(),
		LocalizationService = {},
		Workspace = { CurrentCamera = { ViewportSize = Vector2.new(1920, 1080) } },
	}
	client.Services = services
	local environment = {
		task = task,
		workspace = {
			GetServerTimeNow = function()
				return client.Now
			end,
		},
		Instance = roblox.Instance,
		Vector2 = Vector2,
		Vector3 = roblox.Vector3,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
		Rect = roblox.Rect,
		Color3 = roblox.Color3,
		ColorSequence = roblox.ColorSequence,
		NumberSequence = roblox.NumberSequence,
		Font = roblox.Font,
		Enum = roblox.Enum,
		TweenInfo = {
			new = function(...)
				return { ... }
			end,
		},
	}
	local tree = Tree.new(services, modules, environment)
	-- ReplicatedStorage.Packages is mapped from the Packages folder.
	services.ReplicatedStorage = setmetatable({
		Packages = {
			Trove = { Path = "Packages/_Index/sleitnick_trove@1.8.0/trove" },
			Signal = { Path = "stub/Signal" },
		},
	}, { __index = tree.Node("src/shared") })
	client.Load = tree.Load

	local Layout = tree.Load("src/client/UI/Layout")
	local Primitives = tree.Load("src/client/UI/Primitives")
	function Primitives.On(_trove, object, event, callback)
		client.Handlers[object] = client.Handlers[object] or {}
		client.Handlers[object][event] = callback
	end
	Primitives.OnChange = function() end
	-- Lune instances have no layout: a mounted screen measures as this safe area.
	client.Fit = Layout.Fit(Vector2.new(1920, 1022), Vector2.new(1920, 1080), false)
	client.MenuFit = Layout.Fit(Vector2.new(1920, 1080), Vector2.new(1920, 1080), false, 180)
	tree.Load("src/client/UI/Scale").Measure = function(gui)
		return if gui.DisplayOrder > client.Theme.Layer.Hud then client.MenuFit else client.Fit
	end
	-- Lune cannot measure a 3D model, and draws none.
	function Primitives.Portrait(_model, kit)
		local view = roblox.Instance.new("ViewportFrame")
		view:SetAttribute("Kit", kit)
		return view
	end
	client.Theme = tree.Load("src/client/UI/Theme")
	client.Layout = Layout
	client.UI = tree.Load("src/client/UI")
	-- The Dock's keys in order: every menu that has one.
	client.HudKeys = {}
	for _, menu in tree.Load("src/shared/Config/Menus") do
		if menu.Key then
			table.insert(client.HudKeys, menu.Name)
		end
	end

	-- Starts the real UIController over saved data; returns it.
	function client.Start(data)
		local controller = tree.Load("src/client/Controllers/UIController")
		local changed = H.signal()
		client.Data = data
		-- Call after changing client.Data, as a replica change would.
		function client.Changed()
			changed:Fire()
			client.Flush()
		end
		controller:Init({
			UIController = controller,
			SoundController = {
				PlaySfx = function(_self, name)
					table.insert(client.Sounds, name)
				end,
			},
			DataController = {
				IsLoaded = function()
					return client.Data ~= nil
				end,
				Get = function(_self, path)
					local value = client.Data
					for _, key in path do
						value = if type(value) == "table" then value[key] else nil
					end
					return value
				end,
				Observe = function(_self, _path, callback)
					return changed:Connect(callback)
				end,
			},
		})
		controller.Notified:Connect(function(text)
			table.insert(client.Toasts, text)
		end)
		controller:Start()
		client.Flush()
		return controller
	end
	-- Taps a kit button (a GuiButton instance).
	function client.Tap(button)
		client.Handlers[button].Activated()
		client.Flush()
	end
	return client
end

-- Kit rules every built tree follows: Kit tags, the Theme font, a Theme text size, no TextScaled.
function Client.Audit(root, Theme)
	local sizes = {}
	for _, size in Theme.Text do
		sizes[size] = true
	end
	for _, object in root:GetDescendants() do
		if object:IsA("GuiObject") then
			assert(object:GetAttribute("Kit"), `{object:GetFullName()} has no Kit tag`)
		end
		if object:IsA("TextLabel") or object:IsA("TextBox") then
			assert(object.FontFace.Family == Theme.Font.Body.Family, `{object:GetFullName()} font`)
			assert(not object.TextScaled, `{object:GetFullName()} TextScaled`)
			assert(sizes[object.TextSize], `{object:GetFullName()} TextSize is not a Theme role`)
		end
	end
end

-- The four device profiles (qa/devices.json keys): safe area, full screen and a menu's area (the safe area with the top
-- bar) in rendered px, measured by boot-to-menu
-- on 2026-12-03 (iPhone 17 Pro, Samsung Galaxy S22 Ultra).
Client.Devices = {
	phone = {
		area = Vector2.new(750, 324),
		screen = Vector2.new(874, 402),
		menu = Vector2.new(750, 382),
		bar = 58,
	},
	android = {
		area = Vector2.new(678, 281),
		screen = Vector2.new(678, 339),
		menu = Vector2.new(678, 339),
		bar = 58,
	},
	tablet = {
		area = Vector2.new(1024, 714),
		screen = Vector2.new(1024, 768),
		menu = Vector2.new(1024, 748),
		bar = 34,
	},
	pc = {
		area = Vector2.new(1920, 1022),
		screen = Vector2.new(1920, 1080),
		menu = Vector2.new(1920, 1080),
		bar = 58,
	},
}

return Client
