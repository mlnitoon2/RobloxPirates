local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Passes = require(ReplicatedStorage.Pirates.Gamepasses)
local PassService = {}
local cache = {}

function PassService.refresh(player)
    local result = cache[player] or {}
    for _, p in Passes do
        if p.GamePassID > 0 then
            local ok, owned = pcall(
                MarketplaceService.UserOwnsGamePassAsync,
                MarketplaceService,
                player.UserId,
                p.GamePassID
            )
            if ok then
                result[p.Key] = owned == true
            end
        else
            result[p.Key] = false
        end
    end
    if player.Parent == Players then
        cache[player] = result
        for _, p in Passes do
            player:SetAttribute("PiratesPass_" .. p.Key, result[p.Key] == true)
        end
    end
    return table.clone(result)
end

function PassService.get(player)
    return table.clone(cache[player] or {})
end

function PassService.start()
    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
        if not purchased then
            return
        end
        for _, p in Passes do
            if p.GamePassID > 0 and p.GamePassID == id then
                -- This is Roblox's server event, not a client remote.
                local result = cache[player] or {}
                result[p.Key] = true
                cache[player] = result
                player:SetAttribute("PiratesPass_" .. p.Key, true)
            end
        end
    end)
    Players.PlayerRemoving:Connect(function(player)
        cache[player] = nil
    end)
end
return PassService
