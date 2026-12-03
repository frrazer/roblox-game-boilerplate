--!strict

-- Renders the global top list (ReplicatedStorage attribute "Leaderboard", published by
-- LeaderboardService with shared ranks) on any part tagged Leaderboard that holds a SurfaceGui with a
-- "List" frame and a "RowTemplate" (Rank, Medal, PlayerName, Value). Each board also gets a
-- "View all" prompt that opens the Leaderboard menu (Screens/Leaderboard.luau), its entry point.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Component = require(ReplicatedStorage.Packages.Component)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UiImages = require(ReplicatedStorage.Config.UiImages)
local abbreviate = require(ReplicatedStorage.Utils.Abbreviate)

type Board = {
	Instance: Instance,
	_controllers: { [string]: any },
	_trove: typeof(Trove.new()),
}

local MEDALS = { UiImages.MedalGold, UiImages.MedalSilver, UiImages.MedalBronze }

-- The prompt sits at the foot of the board's front face, within reach of a player standing in front of it.
local PROMPT_HEIGHT = 3
local PROMPT_REACH = 12

return function(controllers: { [string]: any })
	local Leaderboard = Component.new({ Tag = "Leaderboard" }) :: any

	function Leaderboard.Construct(self: Board)
		self._trove = Trove.new()
		self._controllers = controllers
	end

	function Leaderboard.Start(self: Board)
		local list = self.Instance:FindFirstChild("List", true)
		local template = self.Instance:FindFirstChild("RowTemplate", true)
		if not (list and template and template:IsA("GuiObject")) then
			warn(`[Leaderboard] {self.Instance:GetFullName()} needs a SurfaceGui with List and RowTemplate`)
			return
		end
		template.Visible = false
		local rows = self._trove:Extend()
		local function render()
			rows:Clean()
			local raw = ReplicatedStorage:GetAttribute("Leaderboard")
			local ok, entries =
				pcall(HttpService.JSONDecode, HttpService, if type(raw) == "string" then raw else "[]")
			if not ok or type(entries) ~= "table" then
				return
			end
			for index, entry in entries do
				-- Tied players share a rank (Ranking.luau); older lists without one rank by position.
				local rank = if type(entry.Rank) == "number" then entry.Rank else index
				local row = rows:Add(template:Clone())
				row.Name = `Rank{index}`
				row.LayoutOrder = index
				row.Visible = true
				local texts: { [string]: string } = {
					Rank = tostring(rank),
					PlayerName = tostring(entry.Name),
					Value = abbreviate(if type(entry.Value) == "number" then entry.Value else 0),
				}
				for name, text in texts do
					local label = row:FindFirstChild(name, true)
					if label and label:IsA("TextLabel") then
						label.Text = text
					end
				end
				local medal = row:FindFirstChild("Medal", true)
				if medal and medal:IsA("ImageLabel") then
					medal.Visible = MEDALS[rank] ~= nil
					medal.Image = MEDALS[rank] or ""
				end
				local rankLabel = row:FindFirstChild("Rank", true)
				if rankLabel and rankLabel:IsA("GuiObject") then
					rankLabel.Visible = MEDALS[rank] == nil
				end
				row.Parent = list
			end
		end
		self._trove:Connect(ReplicatedStorage:GetAttributeChangedSignal("Leaderboard"), render)
		render()

		local part = self.Instance
		if part:IsA("BasePart") then
			local anchor = self._trove:Add(Instance.new("Attachment"))
			anchor.Name = "PromptAnchor"
			anchor.Position = Vector3.new(0, PROMPT_HEIGHT - part.Size.Y / 2, -part.Size.Z / 2)
			anchor.Parent = part
			local prompt = self._trove:Add(Instance.new("ProximityPrompt"))
			prompt.Name = "OpenLeaderboard"
			prompt.ActionText = "View all"
			prompt.ObjectText = "Top players"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = PROMPT_REACH
			prompt.RequiresLineOfSight = false
			prompt.Parent = anchor
			self._trove:Connect(prompt.Triggered, function()
				self._controllers.UIController:Open("Leaderboard")
			end)
		end
	end

	function Leaderboard.Stop(self: Board)
		self._trove:Destroy()
	end

	return Leaderboard
end
