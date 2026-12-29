--!strict

-- Finds features by folder (docs/architecture.md, Features): a feature is the set of `Features/<Name>` folders on
-- the server, the client and in shared. The role of a module is its name, so adding or deleting a feature never
-- edits a list:
--   server: *Service (a system), Data (saved fields), Commands (Studio commands), Components/*
--   client: *Controller (a system), Page (a menu page), Screen (a screen that is not a menu), Components/*
local FeatureLoader = {}

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

local function modules(parent: Instance?, pattern: string, out: { any })
	local children: { Instance } = if parent then parent:GetChildren() else {}
	table.sort(children, byName)
	for _, child in children do
		if child:IsA("ModuleScript") and string.match(child.Name, pattern) then
			table.insert(out, (require :: any)(child))
		end
	end
end

local function features(root: Instance): { Instance }
	local folder = root:FindFirstChild("Features")
	local list: { Instance } = if folder then folder:GetChildren() else {}
	table.sort(list, byName)
	return list
end

-- Every feature module directly under `root.Features.<Name>` whose name matches the Lua pattern, required.
function FeatureLoader.Load(root: Instance, pattern: string): { any }
	local out = {}
	for _, feature in features(root) do
		modules(feature, pattern, out)
	end
	return out
end

-- Every component factory: the core's `root.Components`, then each feature's `Components` folder.
function FeatureLoader.Components(root: Instance): { any }
	local out = {}
	modules(root:FindFirstChild("Components"), "", out)
	for _, feature in features(root) do
		modules(feature:FindFirstChild("Components"), "", out)
	end
	return out
end

return FeatureLoader
