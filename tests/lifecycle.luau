--!strict
local Lifecycle = require("../src/shared/Lifecycle")

local log = {}
local function system(name: string, dependencies: { string }, failStart: boolean?): any
	return {
		Name = name,
		Dependencies = dependencies,
		Init = function()
			table.insert(log, `{name}.Init`)
		end,
		Start = function()
			if failStart then
				error("boom")
			end
			table.insert(log, `{name}.Start`)
		end,
		Destroy = function()
			table.insert(log, `{name}.Destroy`)
		end,
	}
end

-- Hooks run Init for all, then Start for all; Destroy runs in reverse.
local runtime = Lifecycle.new({ system("A", {}), system("B", { "A" }) })
runtime:Start()
runtime:Destroy()
assert(table.concat(log, ",") == "A.Init,B.Init,A.Start,B.Start,B.Destroy,A.Destroy", table.concat(log, ","))

-- A failing Start destroys everything already initialised and names the culprit.
table.clear(log)
local ok, message = pcall(function()
	Lifecycle.new({ system("A", {}), system("B", { "A" }, true) }):Start()
end)
assert(not ok and string.find(tostring(message), "[B.Start]", 1, true))
assert(table.concat(log, ",") == "A.Init,B.Init,A.Start,B.Destroy,A.Destroy", table.concat(log, ","))

-- Missing hooks, missing Dependencies, unknown dependencies, cycles and duplicates fail at boot.
local incomplete = system("C", {})
incomplete.Destroy = nil
assert(not pcall(Lifecycle.new, { incomplete }))
local undeclared = system("D", {})
undeclared.Dependencies = nil
assert(not pcall(Lifecycle.new, { undeclared }))
assert(not pcall(Lifecycle.new, { system("B", { "Missing" }) }))
assert(not pcall(Lifecycle.new, { system("A", { "B" }), system("B", { "A" }) }))
assert(not pcall(Lifecycle.new, { system("A", {}), system("A", {}) }))

-- Optional systems may be absent; when present they start first, like a dependency.
local caller = system("E", { "A" })
caller.Optional = { "Missing", "A2" }
assert(pcall(Lifecycle.new, { system("A", {}), system("A2", {}), caller }))
assert(pcall(Lifecycle.new, { system("A", {}), caller }))
table.clear(log)
Lifecycle.new({ caller, system("A2", {}), system("A", {}) }):Start()
assert(string.find(table.concat(log, ","), "A2.Init.*E.Init"), "registration order does not matter")
local badOptional = system("F", {})
badOptional.Optional = "A" :: any
assert(not pcall(Lifecycle.new, { badOptional }))

-- Shutdown: DataService is registered first, so it is destroyed last and only then fires PlayerReleasing for
-- everyone. A service that disconnects its PlayerLoaded/PlayerReleasing connections in Destroy (a Trove, a
-- stored handle) misses that release, so each must be a bare `x.PlayerLoaded:Connect(...)` statement.
do
	local fs = require("@lune/fs")
	local offenders = {}
	local function scan(directory: string)
		for _, name in fs.readDir(directory) do
			local path = `{directory}/{name}`
			if fs.isDir(path) then
				scan(path)
			elseif name ~= "DataService.luau" then
				for number, line in string.split(fs.readFile(path), "\n") do
					for _, signal in { "PlayerLoaded", "PlayerReleasing" } do
						if
							string.find(line, signal, 1, true)
							and string.find(line, "Connect", 1, true)
							and not string.match(line, `^%s*[%w_%.]+%.{signal}:Connect%(`)
						then
							table.insert(offenders, `{path}:{number}`)
						end
					end
				end
			end
		end
	end
	scan("src/server")
	assert(#offenders == 0, `PlayerLoaded/PlayerReleasing kept for cleanup: {table.concat(offenders, ", ")}`)
end

print(
	"PASS lifecycle: order, rollback, required hooks, dependency order, optional systems, shutdown release reaches every service"
)
return true
