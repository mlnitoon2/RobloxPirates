local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)
local LiveBattleRules = require(script.Parent.LiveBattleRules)

local LiveBattleService = {}

local INVITE_SECONDS = 30
local MATCH_SECONDS = 300
local PLAYBACK_SECONDS = 2.5

local invitations = {}
local sessions = {}
local busy = {}
local random = Random.new()
local packets

local function send(player, command, data)
    if player.Parent == Players then
        packets:FireClient(player, command, data or {})
    end
end

local function broadcast(session, command, data)
    for _, player in session.players do
        send(player, command, data)
    end
end

local function eligible(first, second)
    if first == second or sessions[first] or sessions[second] then
        return false
    end
    if not RequestService.isAuthenticated(first) or not RequestService.isAuthenticated(second) then
        return false
    end

    if PlayerDataService.isBattleLocked(first) or PlayerDataService.isBattleLocked(second) then return false end

    local firstProfile = PlayerDataService.getProfile(first)
    local secondProfile = PlayerDataService.getProfile(second)

    if
        not firstProfile
        or not secondProfile
        or firstProfile.world.safe
        or secondProfile.world.safe
        or firstProfile.world.zone ~= secondProfile.world.zone
    then
        return false
    end

    local function hasRaft(profile)
        for _, raft in profile.rafts do
            if raft.state == 0 and raft.current_bp > 0 then
                return true
            end
        end
        return false
    end

    return hasRaft(firstProfile) and hasRaft(secondProfile)
end

local function closeSession(session, command)
    for _, player in session.players do
        if sessions[player] == session then
            sessions[player] = nil
            PlayerDataService.setBattleLocked(player, false)
            send(player, command)
        end
    end
end

local function cancelInvite(invitation)
    invitations[invitation.sender] = nil
    invitations[invitation.receiver] = nil
    send(invitation.receiver, "gs_battle_retreat")
end

local function startMatch(invitation)
    local attacker, defender = invitation.sender, invitation.receiver
    if not eligible(attacker, defender) then
        return false
    end
    if not PlayerDataService.tryLockBattle(attacker) then
        return false
    end

    if not PlayerDataService.tryLockBattle(defender) then
        PlayerDataService.setBattleLocked(attacker, false)
        return false
    end

    local match = LiveBattleRules.new(
        PlayerDataService.getProfile(attacker),
        PlayerDataService.getProfile(defender)
    )
    local session = {
        players = { attacker, defender },
        match = match,
        expiresAt = os.clock() + MATCH_SECONDS,
        nextRollAt = 0,
    }

    invitations[attacker] = nil
    invitations[defender] = nil

    for side, player in session.players do
        sessions[player] = session
        send(player, "gs_live_profile", { player_object = match.fleets[side] })
        send(player, "gs_start_battle", { attacker = side == 1, live = true })
        send(player, "gs_opponent", { player_object = match.fleets[3 - side] })
    end

    return true
end

local function fail(message)
    return { success = false, message = message }
end

local function success()
    return { success = true }
end

local function process(player, command, parameters)
    if command == "invite_battle" then
        local targetId = parameters.opponentUserId
        if type(targetId) ~= "number" or targetId % 1 ~= 0 or targetId <= 0 then
            return fail("Invalid opponent")
        end

        local opponent = Players:GetPlayerByUserId(targetId)
        if
            not opponent
            or invitations[player]
            or invitations[opponent]
            or not eligible(player, opponent)
        then
            return fail("Opponent unavailable")
        end

        local invitation =
            { sender = player, receiver = opponent, expiresAt = os.clock() + INVITE_SECONDS }
        invitations[player] = invitation
        invitations[opponent] = invitation
        send(opponent, "gs_encounter", { opponent_name = player.DisplayName, live = true })
        return success()
    elseif command == "gs_encounter_response" then
        local invitation = invitations[player]
        if
            not invitation
            or invitation.receiver ~= player
            or type(parameters.attack) ~= "boolean"
        then
            return fail("No encounter")
        end
        if os.clock() > invitation.expiresAt or not parameters.attack then
            cancelInvite(invitation)
            return success()
        end
        if not startMatch(invitation) then
            cancelInvite(invitation)
            return fail("Opponent unavailable")
        end
        return success()
    end

    local session = sessions[player]
    if not session then
        return fail("No active battle")
    end
    if os.clock() > session.expiresAt then
        closeSession(session, "gs_battle_retreat")
        return success()
    end

    local side = session.players[1] == player and 1 or 2
    local match = session.match
    local sync = match.sync

    if command == "gs_battle_retreat" then
        closeSession(session, command)
        return success()
    elseif command == "gs_battle_plunder" then
        if match.phase ~= "over" or os.clock() < session.nextRollAt then
            return fail("Battle still in progress")
        end
        -- Live outcomes stay in the session until original persistence and
        -- plunder rules are recovered. Do not invent permanent profile writes.
        sessions[player] = nil
        PlayerDataService.setBattleLocked(player, false)
        send(player, command)
        if not sessions[session.players[3 - side]] then
            session.finished = true
        end
        return success()
    end

    if parameters.sync_counter ~= sync then
        return fail("Battle out of sync")
    end

    if command == "gs_battle_position" then
        if
            side ~= 1
            or not LiveBattleRules.position(match, parameters.attack_x, parameters.attack_y)
        then
            return fail("Invalid position")
        end
        broadcast(
            session,
            command,
            {
                sync_counter = sync,
                attack_position_okay = true,
                attack_x = parameters.attack_x,
                attack_y = parameters.attack_y,
            }
        )
    elseif command == "gs_battle_select_raft" then
        if
            side ~= 1
            or not LiveBattleRules.select(match, parameters.attack_raft, parameters.defend_raft)
        then
            return fail("Invalid raft selection")
        end
        broadcast(
            session,
            command,
            {
                sync_counter = sync,
                attack_raft = parameters.attack_raft,
                defend_raft = parameters.defend_raft,
            }
        )
    elseif command == "gs_battle_client_ready" then
        if os.clock() < session.nextRollAt or not LiveBattleRules.ready(match, side) then
            return fail("Not ready")
        end
        send(player, command, { sync_counter = sync })
    elseif command == "gs_battle_attack" or command == "gs_battle_defend" then
        if (command == "gs_battle_attack") ~= (side == 1) then
            return fail("Wrong battle stance")
        end

        local count = side == 1 and parameters.attack_dice or parameters.defend_dice
        local accepted, results = LiveBattleRules.submit(match, side, count, function()
            return random:NextInteger(1, 6)
        end)
        if not accepted then
            return fail("Invalid dice selection")
        end

        if results then
            session.nextRollAt = os.clock() + PLAYBACK_SECONDS
            send(session.players[1], "gs_battle_attack", { sync_counter = sync, results = results })
            send(session.players[2], "gs_battle_defend", { sync_counter = sync, results = results })

            if match.phase == "over" then
                for playerSide, participant in session.players do
                    send(
                        participant,
                        "gs_battle_over",
                        { winner = match.winner == playerSide, draw = match.winner == 0 }
                    )
                end
            end
        end
    else
        return fail("Unsupported battle command")
    end

    session.expiresAt = os.clock() + MATCH_SECONDS
    return success()
end

function LiveBattleService.start()
    packets = Instance.new("RemoteEvent")
    packets.Name = "LiveBattlePackets"
    packets.Parent = ReplicatedStorage

    local remote = Instance.new("RemoteFunction")
    remote.Name = "LiveBattleRequest"
    remote.OnServerInvoke = function(player, command, parameters)
        if
            not RequestService.isAuthenticated(player)
            or not RequestService.allow(player)
            or type(command) ~= "string"
            or #command > 64
            or type(parameters) ~= "table"
            or busy[player]
        then
            return fail("Invalid request")
        end

        local count = 0
        for key, value in parameters do
            count += 1
            if count > 8 or type(key) ~= "string" or #key > 40 then
                return fail("Invalid parameters")
            end
            if type(value) == "number" then
                if value ~= value or math.abs(value) == math.huge or value % 1 ~= 0 then
                    return fail("Invalid number")
                end
            elseif type(value) ~= "boolean" then
                return fail("Invalid parameters")
            end
        end

        busy[player] = true
        local ok, result = pcall(process, player, command, parameters)
        busy[player] = nil
        if not ok then
            warn("Live battle request:", result)
            return fail("Battle request failed")
        end
        return result
    end
    remote.Parent = ReplicatedStorage

    task.spawn(function()
        while task.wait(5) do
            local now = os.clock()
            for player, invitation in table.clone(invitations) do
                if invitations[player] and now > invitation.expiresAt then
                    cancelInvite(invitation)
                end
            end
            for player, session in table.clone(sessions) do
                if sessions[player] and now > session.expiresAt then
                    closeSession(session, "gs_battle_retreat")
                end
            end
        end
    end)
end

function LiveBattleService.removePlayer(player)
    local invitation = invitations[player]
    if invitation then
        cancelInvite(invitation)
    end
    local session = sessions[player]
    if session then
        closeSession(session, "gs_battle_retreat")
    end
    busy[player] = nil
end

return LiveBattleService
