local NativeTuning = require(game:GetService("ReplicatedStorage").StaticData.tuning)
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)
local LiveBattleRules = require(script.Parent.LiveBattleRules)
local Salvage = require(script.Parent.BattleSalvage)
local Blueprints = require(ReplicatedStorage.StaticData.blueprints)
local World = require(script.Parent.WorldDirectory)
local TeleportService = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local transferTickets = MemoryStoreService:GetHashMap("RaftPiratesLiveTransferV1")
local transferring = {}

local LiveBattleService = {}

local INVITE_SECONDS = 30
local MATCH_SECONDS = 300
local PLAYBACK_SECONDS = 2.5
local WIN_REWARD = 25
local REWARD_COOLDOWN = 60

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

    if PlayerDataService.isBattleLocked(first) or PlayerDataService.isBattleLocked(second) then
        return false
    end

    local firstProfile = PlayerDataService.getProfile(first)
    local secondProfile = PlayerDataService.getProfile(second)

    if
        not firstProfile
        or not secondProfile
        or firstProfile.world.safe
        or secondProfile.world.safe
        or firstProfile.world.zone ~= secondProfile.world.zone
        or (firstProfile.world.fleet_battle == true)
            ~= (secondProfile.world.fleet_battle == true)
    then
        return false
    end

    local function hasRaft(profile)
        for _, raft in profile.rafts do
            if LiveBattleRules.combatRaft(raft) then
                return true
            end
        end
        return false
    end

    return hasRaft(firstProfile)
        and hasRaft(secondProfile)
        and World.sameTile(
            firstProfile.world.zone,
            firstProfile.world.x,
            firstProfile.world.y,
            secondProfile.world.x,
            secondProfile.world.y
        )
end

local function closeSession(session, command)
    for _, player in session.players do
        if sessions[player] == session then
            sessions[player] = nil
            PlayerDataService.setBattleLocked(player, false)
            PlayerDataService.leaveEncounter(player)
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
        PlayerDataService.getProfile(defender),
        NativeTuning
    )
    local session = {
        id = HttpService:GenerateGUID(false),
        players = { attacker, defender },
        match = match,
        initialFleets = {
            Salvage.capture(match.fleets[1].rafts),
            Salvage.capture(match.fleets[2].rafts),
        },
        expiresAt = os.clock() + MATCH_SECONDS,
        nextRollAt = 0,
    }

    invitations[attacker] = nil
    invitations[defender] = nil

    for side, player in session.players do
        sessions[player] = session
        send(player, "gs_live_profile", { player_object = match.fleets[side] })
        send(
            player,
            "gs_start_battle",
            { attacker = side == 1, live = true, whole_fleet = match.whole }
        )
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

local function settleRound(session)
    local pending = session.pendingRound
    if not pending then
        return true
    end

    if session.settling then
        return false
    end
    session.settling = true
    local match = session.match
    -- Apply non-rewarded participants first. The rewarded participant is last.
    local order = match.winner == 1 and { 2, 1 } or { 1, 2 }
    for _, side in order do
        local player = session.players[side]
        if not pending.committed[side] then
            local ok, gold = PlayerDataService.commitBattleRound(
                player,
                session.id,
                pending.round,
                pending.changes[side],
                pending.rewards[side],
                pending.materials[side],
                match.phase == "over" and (match.winner == side and "win" or "loss") or nil
            )
            if ok then
                pending.committed[side] = true
                pending.gold[side] = gold
            else
                session.settling = false
                return false
            end
        end
    end
    session.settling = false

    if not pending.committed[1] or not pending.committed[2] then
        return false
    end

    session.pendingRound = nil
    session.nextRollAt = os.clock() + PLAYBACK_SECONDS
    session.expiresAt = os.clock() + MATCH_SECONDS
    local attackingSide = match.attackSide
    for side, participant in session.players do
        send(participant, side == attackingSide and "gs_battle_attack" or "gs_battle_defend", {
            sync_counter = pending.sync,
            results = pending.results,
            reselect = match.phase == "select",
        })
    end

    if match.phase == "over" then
        for side, player in session.players do
            send(player, "gs_battle_over", {
                winner = match.winner == side,
                draw = match.winner == 0,
                gold_reward = pending.gold[side] or 0,
                plunder_materials = match.winner == side and pending.materials[side] or {},
            })
        end
    end
    return true
end

local function process(player, command, parameters)
    if command == "arrive_battle" then
        local join = player:GetJoinData()
        local data = join.TeleportData
        if type(data) ~= "table" or type(data.raftBattleTicket) ~= "string" then
            return success()
        end
        local ticket = data.raftBattleTicket
        if #ticket > 64 then
            return fail("Invalid battle transfer")
        end
        local ok, row = pcall(function()
            return transferTickets:GetAsync(ticket)
        end)
        if
            not ok
            or not row
            or row.userId ~= player.UserId
            or row.jobId ~= game.JobId
            or row.expires < os.time()
        then
            return fail("Battle transfer expired")
        end
        local removed = pcall(function()
            transferTickets:RemoveAsync(ticket)
        end)
        if not removed then
            return fail("Battle transfer could not be claimed")
        end
        local target = Players:GetPlayerByUserId(row.targetId)
        local own, other =
            PlayerDataService.getProfile(player), target and PlayerDataService.getProfile(target)
        if
            not target
            or not own
            or not other
            or own.world.zone ~= other.world.zone
            or not World.sameTile(
                own.world.zone,
                own.world.x,
                own.world.y,
                other.world.x,
                other.world.y
            )
        then
            return fail("Opponent moved")
        end
        return process(player, "invite_battle", { opponentUserId = row.targetId })
    elseif command == "invite_battle" then
        local targetId = parameters.opponentUserId
        if type(targetId) ~= "number" or targetId % 1 ~= 0 or targetId == 0 then
            return fail("Invalid opponent")
        end

        local opponent = Players:GetPlayerByUserId(targetId)
        if not opponent then
            if RunService:IsStudio() then
                return fail("Cross-server transfers require a published experience")
            end
            if invitations[player] or sessions[player] or transferring[player] then
                return fail("Battle already pending")
            end
            local own = PlayerDataService.getProfile(player)
            local target = own and World.lookup(player, own.world.zone, targetId)
            own = PlayerDataService.getProfile(player)
            if not own or (target and target.zone ~= own.world.zone) then
                return fail("Sail to an available pirate first")
            end
            if
                not target
                or target.bot
                or not target.available
                or target.safe == 1
                or (target.fleet_battle == true) ~= (own.world.fleet_battle == true)
                or own.world.safe
                or not target.job_id
                or target.job_id == game.JobId
                or not World.sameTile(
                    own.world.zone,
                    own.world.x,
                    own.world.y,
                    target.map_x,
                    target.map_y
                )
            then
                return fail("Sail to an available pirate first")
            end
            if not PlayerDataService.tryLockBattle(player) then
                return fail("Player data busy")
            end
            local ticket = HttpService:GenerateGUID(false)
            transferring[player] = ticket
            local ok, err = pcall(function()
                transferTickets:SetAsync(ticket, {
                    userId = player.UserId,
                    targetId = targetId,
                    jobId = target.job_id,
                    expires = os.time() + 90,
                }, 90)
                local options = Instance.new("TeleportOptions")
                options.ServerInstanceId = target.job_id
                options:SetTeleportData({ raftBattleTicket = ticket })
                TeleportService:TeleportAsync(game.PlaceId, { player }, options)
            end)
            if not ok then
                transferring[player] = nil
                PlayerDataService.setBattleLocked(player, false)
                pcall(function()
                    transferTickets:RemoveAsync(ticket)
                end)
                warn("Pirate battle transfer:", err)
                return fail("Could not join the pirate's server")
            end
            task.delay(90, function()
                if transferring[player] == ticket then
                    transferring[player] = nil
                    PlayerDataService.setBattleLocked(player, false)
                end
            end)
            return success()
        end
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
        if not startMatch(invitation) then
            return fail("Opponent unavailable")
        end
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
        if command == "gs_battle_retreat" then
            local invitation = invitations[player]
            if invitation then
                cancelInvite(invitation)
            end
            send(player, "gs_battle_retreat")
            return success()
        end
        return fail("No active battle")
    end
    if session.pendingRound then
        if not settleRound(session) then
            return fail("Battle result is being saved")
        end
        return fail("Battle result synchronized; try again")
    end
    if os.clock() > session.expiresAt then
        closeSession(session, "gs_battle_retreat")
        return success()
    end

    local side = session.players[1] == player and 1 or 2
    local match = session.match
    local sync = match.sync

    if command == "gs_battle_retreat" then
        if match.phase == "over" then
            return fail("Collect battle result first")
        end
        if LiveBattleRules.offerRetaliation(match, side) then
            session.retreatInitiator = side
            session.nextRollAt = math.max(session.nextRollAt, os.clock())
            session.expiresAt = os.clock() + INVITE_SECONDS
            for participantSide, participant in session.players do
                send(participant, "gs_swap_stance", {
                    sync_counter = sync,
                    attacker = participantSide == match.attackSide,
                    retaliation_offer = true,
                    can_retaliate = participantSide == match.retaliationSide,
                })
            end
            return success()
        end
        if match.phase == "fight" or session.hasFought then
            -- Declining the attacker\'s retaliation offer is not itself desertion.
            local payer = player
            if
                match.retaliationSide == side
                and not match.retaliationAccepted
                and session.retreatInitiator
            then
                payer = session.players[session.retreatInitiator]
            end
            local profile = PlayerDataService.getProfile(payer)
            if not profile then
                return fail("Player data unavailable")
            end
            local fee = Salvage.retreatFee(profile.materials)
            if
                not PlayerDataService.commitBattleRound(
                    payer,
                    session.id,
                    match.sync + 1,
                    {},
                    0,
                    { ["4"] = -fee },
                    "loss"
                )
            then
                return fail("Unable to save retreat; retry")
            end
        end
        closeSession(session, command)
        return success()
    elseif command == "gs_battle_plunder" then
        if match.phase ~= "over" or os.clock() < session.nextRollAt then
            return fail("Battle still in progress")
        end
        -- The final round already granted plunder through PlayerState. This
        -- acknowledgement only closes the results screen.
        sessions[player] = nil
        PlayerDataService.setBattleLocked(player, false)
        PlayerDataService.leaveEncounter(player)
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
        broadcast(session, command, {
            sync_counter = sync,
            attack_position_okay = true,
            attack_x = parameters.attack_x,
            attack_y = parameters.attack_y,
        })
    elseif command == "gs_battle_select_raft" then
        if os.clock() < session.nextRollAt then
            return fail("Wait for dice playback")
        end
        local ok, complete, attack, defend =
            LiveBattleRules.selectOwn(match, side, parameters.own_raft)
        if not ok then
            return fail("Invalid raft selection")
        end
        if complete then
            broadcast(
                session,
                command,
                { sync_counter = sync, attack_raft = attack, defend_raft = defend }
            )
        end
    elseif command == "gs_battle_client_ready" then
        if
            os.clock() < session.nextRollAt
            or not LiveBattleRules.ready(match, side, parameters.confirm_swap_stance)
        then
            return fail("Not ready")
        end
        if match.retaliationSide and not match.retaliationAccepted then
            return success()
        end
        if match.confirmSwap and match.retaliationSide == side then
            local formerAttacker = 3 - side
            if not match.ready[formerAttacker] then
                LiveBattleRules.ready(match, formerAttacker, false)
            end
            send(
                session.players[formerAttacker],
                "gs_battle_client_ready",
                { sync_counter = sync, retaliation_confirmed = true }
            )
            session.expiresAt = os.clock() + MATCH_SECONDS
            -- Require explicit confirmation only on the first retaliatory round.
            match.confirmSwap = false
        end
        send(player, command, { sync_counter = sync })
    elseif command == "gs_battle_attack" or command == "gs_battle_defend" then
        if (command == "gs_battle_attack") ~= (side == match.attackSide) then
            return fail("Wrong battle stance")
        end

        local count = side == match.attackSide and parameters.attack_dice or parameters.defend_dice
        local accepted, results = LiveBattleRules.submit(match, side, count, function()
            return random:NextInteger(1, 6)
        end, parameters.weapon_id, parameters.target_component_id)
        if not accepted then
            return fail("Invalid dice selection")
        end

        if results then
            session.hasFought = true
            local rewards = { 0, 0 }
            local materials = { {}, {} }
            if match.phase == "over" and match.winner ~= 0 then
                local winnerProfile = PlayerDataService.getProfile(session.players[match.winner])
                if
                    winnerProfile
                    and os.time() - (winnerProfile.last_live_reward_at or 0) >= REWARD_COOLDOWN
                then
                    local loser = 3 - match.winner
                    local loserProfile = PlayerDataService.getProfile(session.players[loser])
                    if loserProfile then
                        materials[match.winner] = Salvage.calculate(
                            session.initialFleets[loser],
                            match.fleets[loser].rafts,
                            Blueprints,
                            winnerProfile.materials
                        )
                        rewards[match.winner] = math.floor(
                            WIN_REWARD
                                * (winnerProfile.perks and winnerProfile.perks.vip and 1.25 or 1)
                        )
                    end
                end
            end

            session.pendingRound = {
                round = match.sync,
                sync = sync,
                results = results,
                changes = {
                    LiveBattleRules.damageForSide(match, 1),
                    LiveBattleRules.damageForSide(match, 2),
                },
                rewards = rewards,
                materials = materials,
                committed = {},
                gold = {},
            }

            if not settleRound(session) then
                -- Retain the exact server-generated result and retry, never reroll.
                return fail("Battle result is being saved")
            end
        end
    else
        return fail("Unsupported battle command")
    end

    session.expiresAt = os.clock() + MATCH_SECONDS
    return success()
end

function LiveBattleService.start()
    TeleportService.TeleportInitFailed:Connect(function(player)
        local ticket = transferring[player]
        if ticket then
            transferring[player] = nil
            PlayerDataService.setBattleLocked(player, false)
            pcall(function()
                transferTickets:RemoveAsync(ticket)
            end)
            warn("Pirate battle transfer failed")
        end
    end)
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
                if
                    sessions[player] == session
                    and player == session.players[1]
                    and session.pendingRound
                then
                    settleRound(session)
                elseif
                    sessions[player] == session
                    and not session.pendingRound
                    and now > session.expiresAt
                then
                    closeSession(session, "gs_battle_retreat")
                end
            end
        end
    end)
end

function LiveBattleService.removePlayer(player)
    transferring[player] = nil
    local invitation = invitations[player]
    if invitation then
        cancelInvite(invitation)
    end
    local session = sessions[player]
    if session then
        if session.pendingRound and not settleRound(session) then
            warn("Live battle round partially committed during disconnect", session.id)
        end
        closeSession(session, "gs_battle_retreat")
    end
    busy[player] = nil
end

return LiveBattleService
