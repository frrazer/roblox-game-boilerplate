--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local data = { Cash = 0, Receipts = {} }
local player = {}
local market = {}
local grants = 0
local savesSucceed = true
local connected = true
-- Called inside WaitForSave, while the first callback is still waiting: a concurrent delivery of a receipt.
local duringSave: (() -> ())? = nil
local reports = {}
local services = {
	DataService = {
		GetData = function()
			return if connected then data else nil
		end,
		WaitForSave = function(_self, _player, predicate)
			local nested = duringSave
			duringSave = nil
			if nested then
				nested()
			end
			return savesSucceed and predicate(data)
		end,
	},
	TelemetryService = {
		Purchase = function(_self, reported, kind, sku, price)
			table.insert(reports, { Player = reported, Kind = kind, Sku = sku, Price = price })
		end,
	},
}
local products = {
	[1] = function()
		grants += 1
		data.Cash += 10
		return true
	end,
}
local purchaseService = luau.load(fs.readFile("src/server/Features/Robux/PurchaseService/init.luau"), {
	environment = {
		game = {
			GetService = function(_self, name)
				if name == "MarketplaceService" then
					return market
				end
				return {
					GetPlayerByUserId = function()
						return if connected then player else nil
					end,
				}
			end,
		},
		script = { Products = products },
		require = function(value)
			return value
		end,
		Enum = { ProductPurchaseDecision = { NotProcessedYet = "pending", PurchaseGranted = "granted" } },
		warn = function() end,
	},
})()
purchaseService:Init(services)
purchaseService:Start()
local function receipt(id, productId)
	return market.ProcessReceipt({
		PurchaseId = id,
		PlayerId = 1,
		ProductId = productId or 1,
		CurrencySpent = 49,
	})
end
assert(receipt("first") == "granted")
assert(data.Receipts.first ~= nil, "the receipt id is in the profile before PurchaseGranted")
assert(receipt("first") == "granted" and grants == 1)
assert(#reports == 1, "a replayed receipt is not reported again")
assert(reports[1].Player == player and reports[1].Kind == "Product" and reports[1].Sku == "1")
assert(reports[1].Price == 49, "the Robux actually spent is reported")
for index = 1, 110 do
	assert(receipt(tostring(index)) == "granted")
end
assert(receipt("first") == "granted" and grants == 111, "Old receipts must not be granted again")
savesSucceed = false
assert(receipt("save-failure") == "pending")
assert(receipt("save-failure") == "pending" and grants == 112)
savesSucceed = true
assert(receipt("save-failure") == "granted" and grants == 112)
assert(receipt("unknown", 999) == "pending")
-- A second delivery of the same receipt while the first waits for its save grants nothing more.
local concurrent
duringSave = function()
	concurrent = receipt("concurrent")
end
assert(receipt("concurrent") == "granted" and concurrent == "granted" and grants == 113)
assert(#reports == 113, "every first grant is reported exactly once")
-- Malformed receipts are refused before any grant.
for _, bad in
	{
		{ PlayerId = 1, ProductId = 1 },
		{ PurchaseId = "", PlayerId = 1, ProductId = 1 },
		{ PurchaseId = "x", PlayerId = "1", ProductId = 1 },
		{ PurchaseId = "x", PlayerId = 1, ProductId = "1" },
	}
do
	assert(market.ProcessReceipt(bad) == "pending" and grants == 113)
end
connected = false
assert(receipt("offline") == "pending")
purchaseService:Destroy()
assert(market.ProcessReceipt == nil)
print(
	"PASS receipt replay, save retry, concurrent delivery, malformed receipts, unknown products, disconnected player and purchase reports"
)
return true
