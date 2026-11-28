local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Products = require(ReplicatedStorage.Pirates.DevProducts)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProductService = {}
local ids = {}
for _, product in Products do
    local id = product.DevProductID
    if id > 0 then
        assert(not ids[id], "Duplicate developer product ID")
        ids[id] = product
    end
end

function ProductService.start()
    MarketplaceService.ProcessReceipt = function(receipt)
        local product = ids[receipt.ProductId]
        local player = Players:GetPlayerByUserId(receipt.PlayerId)
        if not product or not player then
            return Enum.ProductPurchaseDecision.NotProcessedYet
        end
        local ok, granted =
            pcall(PlayerDataService.grantProduct, player, tostring(receipt.PurchaseId), product)
        return ok and granted and Enum.ProductPurchaseDecision.PurchaseGranted
            or Enum.ProductPurchaseDecision.NotProcessedYet
    end
end
return ProductService
