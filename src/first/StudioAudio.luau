--!strict

-- Route only this Studio Play client's audio. Settings and each SoundGroup's mix remain intact.
return function(model: DataModel)
	if not model:GetService("RunService"):IsStudio() then
		return
	end

	local world = model:GetService("Workspace")
	local service = model:GetService("SoundService")
	local muted = Instance.new("SoundGroup")
	muted.Name = "StudioSilentOutput"
	muted.Volume = 0
	muted.Parent = service
	local sink = Instance.new("AudioFader")
	sink.Name = "StudioSilentWireOutput"
	sink.Volume = 0
	sink.Parent = service

	local routes: { [Instance]: () -> () } = {}
	local function watch(object: Instance)
		if routes[object] then
			return
		end
		local update
		local signal
		if object:IsA("Sound") then
			local sound = object
			local group = sound.SoundGroup
			update = function()
				if sound.SoundGroup ~= muted then
					group = sound.SoundGroup
				end
				local target = if world:GetAttribute("StudioSound") == true then group else muted
				if sound.SoundGroup ~= target then
					sound.SoundGroup = target
				end
			end
			signal = sound:GetPropertyChangedSignal("SoundGroup")
		elseif object:IsA("Wire") then
			local wire = object
			local output = wire.TargetInstance
			update = function()
				if wire.TargetInstance ~= sink then
					output = wire.TargetInstance
				end
				local target = output
				if
					output
					and output:IsA("AudioDeviceOutput")
					and world:GetAttribute("StudioSound") ~= true
				then
					target = sink
				end
				if wire.TargetInstance ~= target then
					wire.TargetInstance = target
				end
			end
			signal = wire:GetPropertyChangedSignal("TargetInstance")
		else
			return
		end
		routes[object] = update
		signal:Connect(update)
		object.Destroying:Once(function()
			routes[object] = nil
		end)
		update()
	end
	world:GetAttributeChangedSignal("StudioSound"):Connect(function()
		for _, update in routes do
			update()
		end
	end)
	local roots: { Instance } = {
		world,
		service,
		model:GetService("Players"),
		model:GetService("ReplicatedStorage"),
		model:GetService("ReplicatedFirst"),
	}
	for _, root in roots do
		root.DescendantAdded:Connect(watch)
		for _, object in root:GetDescendants() do
			watch(object)
		end
	end
end
