local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerState = require(ReplicatedStorage.Libraries.PlayerState.PlayerStateServer)
local StaticData = require(ReplicatedStorage.StaticData)
local Rules = require(script.Parent.Rules)

local PlayerDataService = {}

local catalogue = Rules.catalogue(StaticData)
local initializedPlayers = {}
local busyPlayers = {}
local battleLockedPlayers = {}

function PlayerDataService.initialize(player: Player): boolean
    if player.Parent ~= Players or not PlayerState.IsPlayerDataReady(player) then
        return false
    end

    local profile = PlayerState.Get(player, "Pirates")
    if type(profile) ~= "table" then
        return false
    end

    local updatedProfile = PlayerState.Clone(profile, true)
    Rules.initialize(updatedProfile, catalogue, os.time(), player.DisplayName)
    updatedProfile.revision = (updatedProfile.revision or 0) + 1

    if not PlayerState.Set(player, "Pirates", updatedProfile) then
        return false
    end

    initializedPlayers[player] = true
    return true
end

function PlayerDataService.isReady(player: Player): boolean
    return initializedPlayers[player] == true
        and player.Parent == Players
        and PlayerState.IsPlayerDataReady(player)
end

function PlayerDataService.getProfile(player: Player)
    if not PlayerDataService.isReady(player) then
        return nil
    end

    return PlayerState.Get(player, "Pirates")
end

function PlayerDataService.execute(player: Player, command: string, parameters: { [string]: any })
    if battleLockedPlayers[player] and command ~= "gs_player" then
        return { success = false, message = "Finish the battle first" }
    end

    if busyPlayers[player] then
        return { success = false, message = "Request in progress" }
    end

    busyPlayers[player] = true

    local success, response = pcall(function()
        if not PlayerDataService.isReady(player) then
            return { success = false, message = "Profile unavailable" }
        end

        if command == "gs_player" then
            return { success = true, revision = PlayerState.GetPath(player, "Pirates.revision") }
        end

        local profile = PlayerState.Get(player, "Pirates")
        if type(profile) ~= "table" then
            return { success = false, message = "Profile unavailable" }
        end

        -- Stage dependent changes before publishing a consistent profile update.
        local updatedProfile = PlayerState.Clone(profile, true)
        local accepted, result =
            Rules.apply(updatedProfile, catalogue, command, parameters, os.time())

        if not accepted then
            return { success = false, message = result }
        end

        updatedProfile.revision = (profile.revision or 0) + 1

        if not PlayerState.Set(player, "Pirates", updatedProfile) then
            return { success = false, message = "Profile update failed" }
        end

        -- Replica handles synchronization. The remote returns acknowledgement only.
        return { success = true, revision = updatedProfile.revision, result = result }
    end)

    busyPlayers[player] = nil

    if not success then
        warn("Pirates request failed", command, response)
        return { success = false, message = "Request failed" }
    end

    return response
end

function PlayerDataService.setBattleLocked(player: Player, locked: boolean)
    battleLockedPlayers[player] = locked and true or nil
end

function PlayerDataService.grantBattleReward(player: Player, goldAmount: number): boolean
    if busyPlayers[player] or not battleLockedPlayers[player] then return false end

    busyPlayers[player] = true
    local success, result = pcall(function()
        local profile = PlayerDataService.getProfile(player)
        if not profile then return false end
        local updatedProfile = PlayerState.Clone(profile, true)
        local balance = updatedProfile.materials["4"] or 0
        if balance + goldAmount > 2147483647 then return false end
        updatedProfile.materials["4"] = balance + goldAmount
        updatedProfile.revision += 1
        return PlayerState.Set(player, "Pirates", updatedProfile) == true
    end)
    busyPlayers[player] = nil
    return success and result
end

function PlayerDataService.removePlayer(player: Player)
    initializedPlayers[player] = nil
    busyPlayers[player] = nil
    battleLockedPlayers[player] = nil
end

return PlayerDataService
