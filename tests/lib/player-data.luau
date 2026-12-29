--!nocheck
-- PlayerData as the server's Registry builds it: the core fields plus every feature's Data module.
local Tree = require("./tree")

local tree = Tree.new({}, {})
local PlayerData = tree.Load("src/server/Data/PlayerData")
for _, fields in tree.Load("src/shared/FeatureLoader").Load(tree.Node("src/server"), "^Data$") do
	PlayerData.Register(fields)
end

return PlayerData
