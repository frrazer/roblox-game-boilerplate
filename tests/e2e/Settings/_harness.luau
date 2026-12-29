-- What the row of a setting shows now: the level of a volume, or its lit option. nil until the data arrives.
function H.setting(menu, name)
	local row = menu:FindFirstChild(name, true)
	local bar = row and row:FindFirstChild("Progress", true)
	if bar and bar.Visible then
		return bar.Label.Text
	end
	for _, key in if row then row:GetDescendants() else {} do
		-- The words of the option not chosen are muted.
		if key:IsA("GuiButton") and key:FindFirstChild("Label", true).TextColor3 == Color3.new(1, 1, 1) then
			return key.Name
		end
	end
	return nil
end
