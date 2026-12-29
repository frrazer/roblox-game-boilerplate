--!strict

-- ProfileStore 1.0.3 calls self.data_store:UpdateAsync during session acquisition.
-- Validate inside that transform so a concurrent write or retry cannot bypass the guard.
local function recognized(value: any): boolean
	if value == nil then
		return true
	end
	if type(value) ~= "table" or type(value.GlobalUpdates) ~= "table" then
		return false
	end
	return (type(value.Data) == "table" and type(value.MetaData) == "table")
		or (value.Data == nil and value.MetaData == nil)
end

return function(store: any, dataStoreState: () -> string)
	return {
		StartSessionAsync = function(_self: any, key: string, options: { Cancel: () -> boolean })
			while (dataStoreState() == "NotReady" or store.is_ready == false) and not options.Cancel() do
				task.wait()
			end
			if options.Cancel() then
				return nil
			end
			if dataStoreState() ~= "Access" then
				return store:StartSessionAsync(key, options) -- ProfileStore's in-memory backend
			end

			local backend = assert(store.data_store, "ProfileStore storage backend unavailable")
			local damaged = false
			local function cancel(): boolean
				return damaged or options.Cancel()
			end
			-- Each acquisition has its own cancellation state. The underlying load queues are shared.
			local view: any = setmetatable({}, { __index = store })
			view.data_store = {
				UpdateAsync = function(_backend: any, updateKey: string, transform: any)
					return backend:UpdateAsync(updateKey, function(value: any, info: any)
						if not recognized(value) then
							damaged = true
							return nil
						end
						return transform(value, info)
					end)
				end,
			}
			local profile = view:StartSessionAsync(key, { Cancel = cancel })
			view.data_store = nil -- Active profiles use the original backend for normal saves and release.
			if damaged then
				error("DamagedProfileEnvelope")
			end
			return profile
		end,
	}
end
