local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerState = require(ReplicatedStorage.Libraries.PlayerState.PlayerStateServer)
local StaticData = require(ReplicatedStorage.StaticData)
local PlayerDataService = require(ServerScriptService.PiratesServerModules.PlayerDataService)
local RequestService = require(ServerScriptService.PiratesServerModules.RequestService)
local SmartBloxService = require(ServerScriptService.PiratesServerModules.SmartBloxService)
local BattleService = require(ServerScriptService.PiratesServerModules.BattleService)
local LiveBattleService = require(ServerScriptService.PiratesServerModules.LiveBattleService)
local ProductService = require(ServerScriptService.PiratesServerModules.ProductService)
local PassService = require(ServerScriptService.PiratesServerModules.PassService)
local World = require(ServerScriptService.PiratesServerModules.WorldDirectory)
local OfflineRaid = require(ServerScriptService.PiratesServerModules.OfflineRaidService)

assert(
    #StaticData.grid_objects > 0 and #StaticData.blueprints > 0,
    "Import the original static data before starting"
)

local loadingPlayers = {}

local function onPlayerAdded(player: Player)
    if loadingPlayers[player] then
        return
    end

    loadingPlayers[player] = true

    if not OfflineRaid.beginLogin(player) then
        loadingPlayers[player] = nil
        if player.Parent == Players then
            player:Kick("Your fleet is being saved after a battle. Please rejoin shortly.")
        end
        return
    end

    if PlayerState.Init(player) and player.Parent == Players then
        if not PlayerDataService.initialize(player) then
            player:Kick("Failed to initialize pirate data")
        end
    else
        OfflineRaid.close(player, nil)
        loadingPlayers[player] = nil
    end
end

local function onPlayerRemoving(player: Player)
    loadingPlayers[player] = nil
    LiveBattleService.removePlayer(player)
    BattleService.removePlayer(player)
    RequestService.removePlayer(player)
    PlayerDataService.removePlayer(player)
end

-- Finalize any pending battle while the profile is still loaded.
PlayerState.BeforeRelease:Connect(onPlayerRemoving)
PlayerState.ProfileUnloaded:Connect(onPlayerRemoving)
Players.PlayerRemoving:Connect(function(player)
    if not PlayerState.IsPlayerDataReady(player) then
        loadingPlayers[player] = nil
    end
end)
Players.PlayerAdded:Connect(onPlayerAdded)

for _, player in Players:GetPlayers() do
    task.spawn(onPlayerAdded, player)
end

World.start()
PassService.start()
ProductService.start()
RequestService.start()
BattleService.start()
LiveBattleService.start()
SmartBloxService.start()
