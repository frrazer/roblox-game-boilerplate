--!nocheck
-- The game's module tree under Lune: `script`, `require` and `game:GetService` over the files Rojo maps, so real modules
-- load as they do in the engine and folder scans (FeatureLoader) see the real folders.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Tree = {}

-- Read up front: Lune's file calls yield, which a metamethod or a stubbed task may not. Path without extension -> source;
-- folder -> child names in order.
local sources: { [string]: string }, folders: { [string]: { string } } = {}, {}
local function index(path)
	folders[path] = {}
	for _, file in fs.readDir(path) do
		local child = `{path}/{file}`
		if fs.isDir(child) then
			index(child)
			table.insert(folders[path], file)
		elseif string.match(file, "%.luau$") then
			local name = string.gsub(file, "%.luau$", "")
			sources[`{path}/{name}`] = fs.readFile(child)
			if name ~= "init" then
				table.insert(folders[path], name)
			end
		end
	end
end
for _, path in { "src", "Packages/_Index/sleitnick_trove@1.8.0/trove" } do
	index(path)
end

local ROOTS = { ReplicatedStorage = "src/shared", ServerScriptService = "src/server" }

-- services: { [name]: stub } for GetService. modules: { [path]: value } returned instead of loading that file or folder.
-- environment: extra globals for every module.
function Tree.new(services, modules, environment)
	local tree = {}
	local nodes, loaded = {}, {}

	local function exists(path)
		return modules[path] ~= nil or sources[path] ~= nil or folders[path] ~= nil
	end
	local function node(path)
		if nodes[path] then
			return nodes[path]
		end
		local self = { Name = string.match(path, "[^/]+$"), Path = path }
		function self.GetChildren()
			local children = {}
			for _, name in folders[path] or {} do
				table.insert(children, node(`{path}/{name}`))
			end
			return children
		end
		function self.FindFirstChild(_self, name)
			return if exists(`{path}/{name}`) then node(`{path}/{name}`) else nil
		end
		function self.WaitForChild(_self, name)
			return node(`{path}/{name}`)
		end
		function self.IsA(_self, class)
			return class == "ModuleScript" and (sources[path] or sources[`{path}/init`]) ~= nil
		end
		function self.GetFullName()
			return path
		end
		function self.GetAttribute()
			return nil
		end
		setmetatable(self, {
			__index = function(_, key)
				if key == "Parent" then
					return node(string.match(path, "^(.*)/[^/]+$"))
				end
				assert(exists(`{path}/{key}`), `{key} is not a valid member of {path}`)
				return node(`{path}/{key}`)
			end,
		})
		nodes[path] = self
		return self
	end

	local env = { game = { PlaceId = 0 } }
	function env.game.GetService(_self, name)
		return services[name] or node(assert(ROOTS[name], `no fake service {name}`))
	end
	function env.require(target)
		return tree.Load(target.Path)
	end
	for key, value in environment or {} do
		env[key] = value
	end

	-- The module at a path without its extension ("src/client/UI").
	function tree.Load(path)
		if modules[path] ~= nil then
			return modules[path]
		end
		if loaded[path] == nil then
			local source = sources[path] or sources[`{path}/init`]
			local own = table.clone(env)
			own.script = node(path)
			loaded[path] =
				luau.load(assert(source, `no module {path}`), { debugName = path, environment = own })()
		end
		return loaded[path]
	end
	tree.Node = node
	return tree
end

return Tree
