local NativeTuning = require(game:GetService("ReplicatedStorage").StaticData.tuning)
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerState = require(ReplicatedStorage.Libraries.PlayerState.PlayerStateServer)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)
local BattleRules = require(script.Parent.BattleRules)
local Salvage = require(script.Parent.BattleSalvage)
local Blueprints = require(ReplicatedStorage.StaticData.blueprints)
local World = require(script.Parent.WorldDirectory)
local OfflineRaid = require(script.Parent.OfflineRaidService)

local BattleService = {}

local BATTLE_TIMEOUT = 300
local REWARD_COOLDOWN = 60

local battles = {}
local busyPlayers = {}
local random = Random.new()

local function validParameters(parameters)
    if type(parameters) ~= "table" then
        return false
    end
    local count = 0
    for key, value in parameters do
        count += 1
        if count > 8 or type(key) ~= "string" or #key > 40 then
            return false
        end
        if type(value) == "number" then
            if value ~= value or math.abs(value) == math.huge or value % 1 ~= 0 then
                return false
            end
        elseif type(value) ~= "boolean" then
            return false
        end
    end
    return true
end

local function getOpponents(player)
    local profile = PlayerDataService.getProfile(player)
    local opponents = {}
    if not profile then
        return opponents
    end
    for _, row in World.list(player, profile.world.zone) do
        if row.safe == 0 and row.available and row.battle_points > 0 then
            table.insert(opponents, {
                userId = row.user_id,
                displayName = row.display_name,
                battlePoints = row.battle_points,
                mapX = row.map_x,
                mapY = row.map_y,
                bot = row.bot,
                snapshot = row.snapshot == true,
                vip = row.vip == true,
                localServer = row.local_server,
            })
        end
    end
    return opponents
end

local function startBattle(player, opponentUserId, debugBattle)
    if battles[player] then
        return { success = false, message = "Battle already active" }
    end

    local ownProfile = PlayerDataService.getProfile(player)
    if not ownProfile or (ownProfile.world.safe and not debugBattle) then
        return { success = false, message = "Sail outside the safe zone first" }
    end

    local opponentProfile
    local offlineRow
    if debugBattle then
        local opponent = Players:GetPlayerByUserId(opponentUserId)
        if opponent and opponent ~= player then
            opponentProfile = PlayerDataService.getProfile(opponent)
        end
        if not opponentProfile then
            local row = World.lookup(player, ownProfile.world.zone, opponentUserId)
            if row and row.rafts then
                opponentProfile = {
                    display_name = row.display_name,
                    perks = { vip = row.vip == true },
                    rafts = row.rafts,
                    world = { fleet_battle = row.fleet_battle == true },
                    bot_tier = row.bot_tier,
                    boss = row.boss == true,
                    boss_reward = row.boss_reward,
                }
            end
        end
    else
        if opponentUserId > 0 then
            return { success = false, message = "Use live battle for real pirates" }
        end
        local row = World.lookup(player, ownProfile.world.zone, opponentUserId)
        -- A MemoryStore lookup yields. Re-read the attacker's actual profile
        -- before validating position or taking the battle lock.
        ownProfile = PlayerDataService.getProfile(player)
        if not ownProfile or ownProfile.world.safe then
            return { success = false, message = "Sail outside the safe zone first" }
        end
        if
            row
            and row.zone == ownProfile.world.zone
            and (row.fleet_battle == true) == (ownProfile.world.fleet_battle == true)
            and row.safe == 0
            and row.available
            and row.rafts
            and row.battle_points > 0
        then
            -- All world encounters are coordinate-validated on the server.
            if
                not World.sameTile(
                    ownProfile.world.zone,
                    ownProfile.world.x,
                    ownProfile.world.y,
                    row.map_x,
                    row.map_y
                )
            then
                return { success = false, message = "Sail to that pirate first" }
            end
            if row.snapshot then
                offlineRow = row
            end
            opponentProfile = {
                display_name = row.display_name,
                perks = { vip = row.vip == true },
                rafts = row.rafts,
                world = { fleet_battle = row.fleet_battle == true },
                bot_tier = row.bot_tier,
                snapshot = row.snapshot == true,
                boss = row.boss == true,
                boss_reward = row.boss_reward,
            }
        end
    end
    if not opponentProfile then
        return { success = false, message = "Opponent unavailable" }
    end

    local ownAlive = false
    for _, raft in ownProfile.rafts do
        if BattleRules.combatRaft(raft) then
            ownAlive = true
            break
        end
    end
    if not ownAlive then
        return { success = false, message = "Build or repair a combat raft first" }
    end
    local enemyAlive = false
    for _, raft in opponentProfile.rafts do
        if BattleRules.combatRaft(raft) then
            enemyAlive = true
            break
        end
    end
    if not enemyAlive then
        return { success = false, message = "Opponent has no operational fighters" }
    end
    local battleId = HttpService:GenerateGUID(false)
    if not PlayerDataService.tryLockBattle(player) then
        return { success = false, message = "Player data busy" }
    end
    if offlineRow then
        local fresh = OfflineRaid.acquire(
            offlineRow.owner_id,
            battleId,
            offlineRow.generation,
            ownProfile.world.zone,
            ownProfile.world.fleet_battle == true
        )
        local eligible = false
        if fresh and PlayerDataService.isReady(player) then
            for _, raft in fresh.rafts do
                if BattleRules.combatRaft(raft) then
                    eligible = true
                    break
                end
            end
        end
        if not eligible then
            OfflineRaid.release(offlineRow.owner_id, battleId)
            PlayerDataService.setBattleLocked(player, false)
            return { success = false, message = "Pirate unavailable or already in battle" }
        end
        opponentProfile.rafts = fresh.rafts
        opponentProfile.display_name = fresh.display_name
        opponentProfile.perks = { vip = fresh.vip == true }
    end
    local battle = BattleRules.new(
        PlayerState.Clone(ownProfile, true),
        PlayerState.Clone(opponentProfile, true),
        true,
        NativeTuning
    )
    battle.initialEnemy = Salvage.capture(battle.opponentRafts)
    battle.debug = debugBattle == true
    battle.bot = opponentUserId < 0
    battle.snapshot = opponentProfile.snapshot == true
    battle.boss = opponentProfile.boss == true
    battle.bossReward = opponentProfile.boss_reward or (battle.snapshot and 35 or 25)
    battle.whole = not battle.debug and ownProfile.world.fleet_battle == true
    battle.fairFight = not battle.debug or opponentUserId < 0
    battle.id = battleId
    if offlineRow then
        battle.offlineOwner = offlineRow.owner_id
        battle.offlineOriginalIds = {}
        for index, raft in opponentProfile.rafts do
            battle.offlineOriginalIds[index] = raft.user_raft_id
        end
    end
    battle.expiresAt = os.clock() + BATTLE_TIMEOUT
    battle.nextRollAt = 0
    battles[player] = battle

    return { success = true, packets = BattleRules.startPackets(battle) }
end

local function clearBattle(player)
    if not battles[player] then
        return
    end
    local battle = battles[player]
    battles[player] = nil
    if battle.offlineOwner then
        OfflineRaid.release(battle.offlineOwner, battle.id)
    end
    PlayerDataService.setBattleLocked(player, false)
    if not battle.debug then
        PlayerDataService.leaveEncounter(player)
    end
end

local function process(player, command, parameters)
    if command == "list_opponents" then
        return { success = true, opponents = getOpponents(player) }
    end
    if command == "start_battle" or command == "gs_debug_battle" then
        if command == "gs_debug_battle" and player.Name ~= "mlnitoon2" then
            return { success = false, message = "Unauthorized" }
        end
        if type(parameters.opponentUserId) ~= "number" or parameters.opponentUserId == 0 then
            return { success = false, message = "Invalid opponent" }
        end
        return startBattle(player, parameters.opponentUserId, command == "gs_debug_battle")
    end

    local battle = battles[player]
    if not battle then
        return { success = true, packets = { { command = "gs_battle_retreat", data = {} } } }
    end
    if os.clock() > battle.expiresAt then
        clearBattle(player)
        return { success = true, packets = { { command = "gs_battle_retreat", data = {} } } }
    end

    if command == "gs_battle_client_ready" and os.clock() < battle.nextRollAt then
        return { success = false, message = "Wait for dice playback" }
    end

    if command == "gs_battle_plunder" and os.clock() < battle.nextRollAt then
        return { success = false, message = "Wait for dice playback" }
    end
    local pending = battle.pendingOffline
    local isRoll = command == "gs_battle_attack" or command == "gs_battle_defend"
    if pending and not isRoll and command ~= "gs_battle_retreat" then
        return { success = false, message = "Retry the interrupted roll first" }
    end
    -- Stage combat so failed persistence cannot advance the authoritative round.
    local staged = table.clone(battle)
    staged.pendingOffline = nil
    staged.ownRafts = PlayerState.Clone(battle.ownRafts, true)
    staged.opponentRafts = PlayerState.Clone(battle.opponentRafts, true)
    if battle.ownRaft then
        for _, raft in staged.ownRafts do
            if raft.user_raft_id == battle.ownRaft.user_raft_id then
                staged.ownRaft = raft
            end
        end
    end
    if battle.opponentRaft then
        for _, raft in staged.opponentRafts do
            if raft.user_raft_id == battle.opponentRaft.user_raft_id then
                staged.opponentRaft = raft
            end
        end
    end
    local accepted, packets, completion = BattleRules.apply(staged, command, parameters, function()
        return random:NextInteger(1, 6)
    end, function()
        return random:NextInteger(1, 100)
    end)

    if pending and isRoll then
        if command ~= pending.command or parameters.sync_counter ~= battle.sync then
            return { success = false, message = "Retry the interrupted roll" }
        end
        accepted, staged, packets, completion =
            true, pending.staged, pending.packets, pending.completion
    end
    if not accepted then
        return { success = false, message = packets }
    end

    if isRoll then
        if staged.offlineOwner then
            battle.pendingOffline = pending
                or { staged = staged, packets = packets, completion = completion, command = command }
            local changes = {}
            for i, raft in staged.opponentRafts do
                local parts = {}
                for _, part in raft.components do
                    table.insert(parts, { id = part.user_raft_component_id, bp = part.current_bp })
                end
                table.insert(
                    changes,
                    { id = staged.offlineOriginalIds[i], bp = raft.current_bp, components = parts }
                )
            end
            local ok, row = OfflineRaid.commit(staged.offlineOwner, staged.id, staged.sync, changes)
            if not ok then
                if row == "closed" then
                    clearBattle(player)
                    return {
                        success = true,
                        packets = { { command = "gs_battle_retreat", data = {} } },
                    }
                end
                return { success = false, message = "Unable to save raid damage; retry" }
            end
            if row then
                World.publishOffline(row)
            end
        end
        if not staged.debug then
            local changes = {}
            for _, raft in staged.ownRafts do
                local parts = {}
                for _, part in raft.components do
                    table.insert(parts, { id = part.user_raft_component_id, bp = part.current_bp })
                end
                table.insert(
                    changes,
                    { id = raft.user_raft_id, bp = raft.current_bp, components = parts }
                )
            end
            local ok =
                PlayerDataService.commitBattleRound(player, staged.id, staged.sync, changes, 0, {})
            if not ok then
                return { success = false, message = "Unable to save damage; retry" }
            end
        end
        staged.hasFought = true
        staged.nextRollAt = os.clock() + 2.5
        if staged.phase == "over" then
            local profile = PlayerDataService.getProfile(player)
            local reward = not staged.debug
                    and staged.won
                    and profile
                    and os.time() - (profile.last_live_reward_at or 0) >= REWARD_COOLDOWN
                    and math.min(
                        math.floor(
                            (staged.bossReward or 25)
                                * (profile.perks and profile.perks.vip and 1.25 or 1)
                        ),
                        2147483647 - (profile.materials["4"] or 0)
                    )
                or 0
            staged.reward = reward
            staged.salvage = reward > 0
                    and Salvage.calculate(
                        staged.initialEnemy,
                        staged.opponentRafts,
                        Blueprints,
                        profile.materials
                    )
                or {}
            for _, packet in packets do
                if packet.command == "gs_battle_over" then
                    packet.data.gold_reward = reward
                    packet.data.plunder_materials = staged.salvage
                    packet.data.boss = staged.boss
                end
            end
        end
    end
    battle = staged
    battles[player] = battle

    if completion == "plunder" then
        if os.clock() < battle.nextRollAt then
            return { success = false, message = "Wait for dice playback" }
        end
        if not battle.debug then
            local profile = PlayerDataService.getProfile(player)
            if not profile then
                return { success = false, message = "Unable to collect reward" }
            end
            local reward = battle.reward or 0
            local committed = PlayerDataService.commitBattleRound(
                player,
                battle.id,
                battle.sync + 1,
                {},
                reward,
                battle.salvage or {},
                battle.won and (battle.boss and "boss_win" or "win") or "loss"
            )
            if not committed then
                return { success = false, message = "Unable to collect reward" }
            end
        end
        clearBattle(player)
    elseif completion == "end" then
        if not battle.debug and (battle.hasFought or battle.phase == "fight") then
            local profile = PlayerDataService.getProfile(player)
            if not profile then
                return { success = false, message = "Player data unavailable" }
            end
            local fee = Salvage.retreatFee(profile.materials)
            if
                not PlayerDataService.commitBattleRound(
                    player,
                    battle.id,
                    battle.sync + 1,
                    {},
                    0,
                    { ["4"] = -fee },
                    "loss"
                )
            then
                return { success = false, message = "Unable to save retreat; retry" }
            end
        end
        clearBattle(player)
    end

    battle.expiresAt = os.clock() + BATTLE_TIMEOUT
    return { success = true, packets = packets }
end

function BattleService.start()
    local battleRequest = Instance.new("RemoteFunction")
    battleRequest.Name = "BattleRequest"
    battleRequest.OnServerInvoke = function(player, command, parameters)
        if not RequestService.isAuthenticated(player) or not RequestService.allow(player) then
            return { success = false, message = "Not authenticated or rate limited" }
        end
        if
            type(command) ~= "string"
            or #command > 64
            or not validParameters(parameters)
            or busyPlayers[player]
        then
            return { success = false, message = "Invalid battle request" }
        end

        busyPlayers[player] = true
        local success, response = pcall(process, player, command, parameters)
        busyPlayers[player] = nil

        if not success then
            warn("Battle request failed", response)
            return { success = false, message = "Battle request failed" }
        end
        return response
    end
    battleRequest.Parent = ReplicatedStorage

    task.spawn(function()
        while task.wait(15) do
            for player, battle in battles do
                if not busyPlayers[player] and os.clock() > battle.expiresAt then
                    clearBattle(player)
                end
            end
        end
    end)
end

function BattleService.removePlayer(player)
    clearBattle(player)
    busyPlayers[player] = nil
end

return BattleService
