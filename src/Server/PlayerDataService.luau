local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerState = require(ReplicatedStorage.Libraries.PlayerState.PlayerStateServer)
local StaticData = require(ReplicatedStorage.StaticData)
local Rules = require(script.Parent.Rules)
local BattleSettlement = require(script.Parent.BattleSettlement)
local World = require(script.Parent.WorldDirectory)

local PlayerDataService = {}

local catalogue = Rules.catalogue(StaticData)
local initializedPlayers = {}
local busyPlayers = {}
local battleLockedPlayers = {}
local sonarVisible = {}

local function filtered(player, zone, rows)
    if player.Name == "mlnitoon2" then
        return rows
    end
    local scan = sonarVisible[player]
    if not scan or scan.zone ~= zone or os.clock() >= scan.expires then
        return {}
    end
    local out = {}
    for _, row in rows do
        if scan.ids[row.user_id] then
            table.insert(out, row)
        end
    end
    return out
end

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
    World.publish(player, updatedProfile, false)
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
    if string.sub(command, 1, 6) == "admin_" and player.Name ~= "mlnitoon2" then
        return { success = false, message = "Unauthorized" }
    end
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

        if command == "world_map" then
            return {
                success = true,
                revision = profile.revision,
                result = {
                    infos = filtered(
                        player,
                        profile.world.zone,
                        World.list(player, profile.world.zone)
                    ),
                },
            }
        end
        -- Stage dependent changes before publishing a consistent profile update.
        local updatedProfile = PlayerState.Clone(profile, true)
        local accepted, result
        Rules.updateDaring(updatedProfile, catalogue, os.time())
        if command == "admin_cheat" and parameters.type == "reset_everything" then
            updatedProfile =
                PlayerState.Clone(require(ReplicatedStorage.Pirates.DefaultData).Pirates, true)
            Rules.initialize(updatedProfile, catalogue, os.time(), player.DisplayName)
            accepted, result = true, {}
        elseif command == "admin_cheat" and parameters.type == "player_dup" then
            local target = Players:FindFirstChild(parameters.target)
            local source = target and target:IsA("Player") and PlayerDataService.getProfile(target)
            if not source or target == player then
                return { success = false, message = "Player unavailable" }
            end
            -- Duplicate the fleet only; no account or personal data is copied.
            updatedProfile.rafts = PlayerState.Clone(source.rafts, true)
            updatedProfile.active_dives = {}
            updatedProfile.next_object_id =
                math.max(updatedProfile.next_object_id or 1000, source.next_object_id or 1000)
            accepted, result = true, {}
        elseif command == "admin_reset_fleet" then
            local starter = require(ReplicatedStorage.Pirates.DefaultData).Pirates
            updatedProfile.rafts = PlayerState.Clone(starter.rafts, true)
            updatedProfile.active_dives = {}
            accepted, result = true, {}
        else
            accepted, result =
                Rules.apply(updatedProfile, catalogue, command, parameters, os.time())
        end

        if not accepted then
            return { success = false, message = result }
        end

        Rules.updateDaring(updatedProfile, catalogue, os.time())
        updatedProfile.revision = (profile.revision or 0) + 1

        if not PlayerState.Set(player, "Pirates", updatedProfile) then
            return { success = false, message = "Profile update failed" }
        end

        World.publish(player, updatedProfile, battleLockedPlayers[player] == true)
        if command == "zone_goto" then
            sonarVisible[player] = nil
        end
        if
            command == "ping_sonar"
            or (command == "admin_cheat" and parameters.type == "ping_sonar")
        then
            local rows = World.list(player, updatedProfile.world.zone)
            local ids = {}
            for _, row in rows do
                ids[row.user_id] = true
            end
            sonarVisible[player] =
                { zone = updatedProfile.world.zone, ids = ids, expires = os.clock() + 8 }
            result.sonar_seconds = 8
            result.infos = rows
        elseif command == "gs_map_move" then
            local rows = World.list(player, updatedProfile.world.zone)
            result.encounter = World.encounter(player, updatedProfile, rows)
            result.infos = filtered(player, updatedProfile.world.zone, rows)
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

function PlayerDataService.isBattleLocked(player: Player): boolean
    return battleLockedPlayers[player] == true
end

function PlayerDataService.tryLockBattle(player: Player): boolean
    if
        busyPlayers[player]
        or battleLockedPlayers[player]
        or not PlayerDataService.isReady(player)
    then
        return false
    end
    battleLockedPlayers[player] = true
    local profile = PlayerDataService.getProfile(player)
    if profile then
        World.publish(player, profile, true)
    end
    return true
end

function PlayerDataService.setBattleLocked(player: Player, locked: boolean)
    battleLockedPlayers[player] = locked and true or nil
    local profile = PlayerDataService.getProfile(player)
    if profile then
        World.publish(player, profile, locked)
    end
end

-- Move after combat without charging a map move or triggering another encounter.

function PlayerDataService.leaveEncounter(player)
    local before = PlayerDataService.getProfile(player)
    if not before then
        return
    end
    local x, y = World.emptyTile(player, before)
    local profile = PlayerDataService.getProfile(player)
    if
        not x
        or not profile
        or profile.world.zone ~= before.world.zone
        or profile.world.x ~= before.world.x
        or profile.world.y ~= before.world.y
        or battleLockedPlayers[player]
    then
        return
    end
    local updated = PlayerState.Clone(profile, true)
    updated.world.x, updated.world.y, updated.world.safe = x, y, false
    Rules.updateDaring(updated, catalogue, os.time())
    updated.revision = (profile.revision or 0) + 1
    if PlayerState.Set(player, "Pirates", updated) then
        World.publish(player, updated, false)
    end
end

function PlayerDataService.commitBattleRound(
    player: Player,
    matchId: string,
    round: number,
    changes,
    gold: number,
    materials,
    outcome
)
    if busyPlayers[player] or not battleLockedPlayers[player] then
        return false, 0
    end

    busyPlayers[player] = true
    local success, committed, awarded = pcall(function()
        -- PlayerRemoving can run after Parent changes; use the loaded profile
        -- while PlayerState still owns it rather than the gameplay readiness gate.
        if not PlayerState.IsPlayerDataReady(player) then
            return false, 0
        end
        local profile = PlayerState.Get(player, "Pirates")
        if not profile then
            return false, 0
        end

        local updatedProfile = PlayerState.Clone(profile, true)
        local accepted, changed, amount = BattleSettlement.apply(
            updatedProfile,
            matchId,
            round,
            changes,
            gold,
            os.time(),
            materials
        )
        if not accepted then
            return false, 0
        end
        if changed then
            Rules.updateDaring(updatedProfile, catalogue, os.time())
            if outcome then
                Rules.advanceQuest(updatedProfile, catalogue, "battle_finish")
                if outcome == "win" then
                    Rules.advanceQuest(updatedProfile, catalogue, "battle_win")
                end
            end
        end
        if changed and not PlayerState.Set(player, "Pirates", updatedProfile) then
            return false, 0
        end
        if changed then
            World.publish(player, updatedProfile, true)
        end
        return true, amount
    end)
    busyPlayers[player] = nil

    return success and committed == true, success and awarded or 0
end

function PlayerDataService.grantBattleReward(player: Player, goldAmount: number): boolean
    if busyPlayers[player] or not battleLockedPlayers[player] then
        return false
    end

    busyPlayers[player] = true
    local success, result = pcall(function()
        local profile = PlayerDataService.getProfile(player)
        if not profile then
            return false
        end
        local updatedProfile = PlayerState.Clone(profile, true)
        local balance = updatedProfile.materials["4"] or 0
        if balance + goldAmount > 2147483647 then
            return false
        end
        updatedProfile.materials["4"] = balance + goldAmount
        updatedProfile.revision += 1
        return PlayerState.Set(player, "Pirates", updatedProfile) == true
    end)
    busyPlayers[player] = nil
    return success and result
end

function PlayerDataService.removePlayer(player: Player)
    World.remove(player)
    sonarVisible[player] = nil
    initializedPlayers[player] = nil
    busyPlayers[player] = nil
    battleLockedPlayers[player] = nil
end

-- Presence expires after 50 seconds; refresh active profiles every 20 seconds.
task.spawn(function()
    while task.wait(20) do
        for player in initializedPlayers do
            local profile = PlayerDataService.getProfile(player)
            if profile then
                World.publish(player, profile, battleLockedPlayers[player] == true)
            end
        end
    end
end)
return PlayerDataService
