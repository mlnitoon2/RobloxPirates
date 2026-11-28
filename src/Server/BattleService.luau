local NativeTuning = require(game:GetService("ReplicatedStorage").StaticData.tuning)
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerState = require(ReplicatedStorage.Libraries.PlayerState.PlayerStateServer)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)
local BattleRules = require(script.Parent.BattleRules)

local BattleService = {}

local BATTLE_TIMEOUT = 300
local REWARD_COOLDOWN = 60

local battles = {}
local busyPlayers = {}
local cooldowns = {}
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

    for _, opponent in Players:GetPlayers() do
        if opponent == player or not RequestService.isAuthenticated(opponent) then
            continue
        end
        local opponentProfile = PlayerDataService.getProfile(opponent)
        if
            not opponentProfile
            or opponentProfile.world.zone ~= profile.world.zone
            or opponentProfile.world.safe
        then
            continue
        end

        local battlePoints = 0
        for _, raft in opponentProfile.rafts do
            if raft.state == 0 then
                battlePoints += raft.current_bp
            end
        end

        if battlePoints > 0 then
            table.insert(opponents, {
                userId = opponent.UserId,
                displayName = opponent.DisplayName,
                battlePoints = battlePoints,
            })
        end
    end

    return opponents
end

local function startBattle(player, opponentUserId, debugBattle)
    if battles[player] then
        return { success = false, message = "Battle already active" }
    end
    if not debugBattle and (cooldowns[player] or 0) > os.clock() then
        return { success = false, message = "Battle cooldown active" }
    end

    local ownProfile = PlayerDataService.getProfile(player)
    if not ownProfile or (ownProfile.world.safe and not debugBattle) then
        return { success = false, message = "Sail outside the safe zone first" }
    end

    local found = debugBattle == true
    for _, opponent in getOpponents(player) do
        if opponent.userId == opponentUserId then
            found = true
            break
        end
    end
    if not found then
        return { success = false, message = "Opponent unavailable" }
    end

    local opponent = Players:GetPlayerByUserId(opponentUserId)
    local opponentProfile = opponent and PlayerDataService.getProfile(opponent)
    if not opponentProfile or opponent == player then
        return { success = false, message = "Opponent unavailable" }
    end

    local battle = BattleRules.new(
        PlayerState.Clone(ownProfile, true),
        PlayerState.Clone(opponentProfile, true),
        true,
        NativeTuning
    )
    battle.debug = debugBattle == true
    battle.id = HttpService:GenerateGUID(false)
    battle.expiresAt = os.clock() + BATTLE_TIMEOUT
    battle.nextRollAt = 0
    if not PlayerDataService.tryLockBattle(player) then
        return { success = false, message = "Player data busy" }
    end
    battles[player] = battle

    return { success = true, packets = BattleRules.startPackets(battle) }
end

local function clearBattle(player)
    if not battles[player] then
        return
    end
    battles[player] = nil
    PlayerDataService.setBattleLocked(player, false)
end

local function process(player, command, parameters)
    if command == "list_opponents" then
        return { success = true, opponents = getOpponents(player) }
    end
    if command == "start_battle" or command == "gs_debug_battle" then
        if command == "gs_debug_battle" and player.Name ~= "mlnitoon2" then
            return { success = false, message = "Unauthorized" }
        end
        if type(parameters.opponentUserId) ~= "number" or parameters.opponentUserId <= 0 then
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

    local accepted, packets, completion = BattleRules.apply(battle, command, parameters, function()
        return random:NextInteger(1, 6)
    end)

    if not accepted then
        return { success = false, message = packets }
    end

    if command == "gs_battle_attack" or command == "gs_battle_defend" then
        battle.nextRollAt = os.clock() + 2.5
    end

    if completion == "plunder" then
        if os.clock() < battle.nextRollAt then
            return { success = false, message = "Wait for dice playback" }
        end
        if battle.won and not battle.debug then
            local profile = PlayerDataService.getProfile(player)
            if not profile then
                return { success = false, message = "Unable to collect reward" }
            end
            local reward = os.time() - (profile.last_live_reward_at or 0) >= REWARD_COOLDOWN and 25
                or 0
            -- Use the same persistent receipt and cooldown as live combat.
            -- Snapshots never mutate the real opponent's profile.
            local committed = PlayerDataService.commitBattleRound(
                player,
                battle.id,
                battle.sync,
                {},
                reward,
                {}
            )
            if not committed then
                return { success = false, message = "Unable to collect reward" }
            end
        end
        cooldowns[player] = os.clock() + REWARD_COOLDOWN
        clearBattle(player)
    elseif completion == "end" then
        cooldowns[player] = os.clock() + REWARD_COOLDOWN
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
    cooldowns[player] = nil
    busyPlayers[player] = nil
end

return BattleService
