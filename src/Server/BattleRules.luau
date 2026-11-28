-- Snapshot battle rules reconstructed from RaftPrivate/server.py.
local BattleRules = {}
local Combat = if script then require(script.Parent.BattleCombat) else require("./BattleCombat")

local function integer(value, minimum, maximum)
    return type(value) == "number"
        and value == value
        and value >= minimum
        and value <= maximum
        and value % 1 == 0
end

local function combatRaft(raft)
    if raft.state ~= 0 or raft.current_bp <= 0 or raft.raft_id == 1 or raft.raft_id == 41 then
        return false
    end
    -- Old protocol/test fixtures can omit the base type.
    if raft.raft_id == nil then
        return true
    end
    for _, p in raft.components or {} do
        local id = p.component_id
        if
            p.state == 0
            and p.current_bp > 0
            and (id == 2 or id == 4 or (id >= 6 and id <= 38 and id ~= 13 and id ~= 14))
        then
            return true
        end
    end
    return false
end

BattleRules.combatRaft = combatRaft

local function findRaft(rafts, id)
    for _, raft in rafts do
        if raft.user_raft_id == id and combatRaft(raft) then
            return raft
        end
    end
end

local function packet(command, data)
    return { command = command, data = data or {} }
end

local function copyRaft(raft)
    local result = table.clone(raft)
    result.components = {}
    for _, component in raft.components or {} do
        table.insert(result.components, table.clone(component))
    end
    return result
end

-- Only combat-capable sections contribute to a bot's remaining morale.
-- Damage to protected core/water sections never affects surrender odds.

function BattleRules.combatBP(rafts)
    local total = 0
    for _, raft in rafts do
        if combatRaft(raft) then
            total += math.max(0, raft.current_bp)
            for _, part in raft.components or {} do
                if part.state == 0 then
                    total += math.max(0, part.current_bp or 0)
                end
            end
        end
    end
    return total
end

function BattleRules.forfeitChance(battle)
    if
        not battle.bot
        or battle.boss
        or battle.snapshot
        or battle.debug
        or battle.phase == "over"
        or (battle.roundsFought or 0) < 2
    then
        return 0
    end
    local remaining = BattleRules.combatBP(battle.opponentRafts)
    local initial = battle.initialBotBP or 0
    local own = BattleRules.combatBP(battle.ownRafts)
    if initial <= 0 or remaining <= 0 or own <= 0 or remaining > own * 0.6 then
        return 0
    end
    local fraction = remaining / initial
    if fraction <= 0.15 then
        return 4
    end
    if fraction <= 0.30 then
        return 2
    end
    return 0
end

function BattleRules.new(ownProfile, opponentProfile, attacker, tuning)
    local highestId = 1000000
    local ownRafts = {}

    for _, raft in ownProfile.rafts do
        highestId = math.max(highestId, raft.user_raft_id)
        table.insert(ownRafts, copyRaft(raft))
    end

    local opponentRafts = {}
    for index, raft in opponentProfile.rafts do
        local copy = copyRaft(raft)
        copy.user_raft_id = highestId + index
        table.insert(opponentRafts, copy)
    end

    return {
        phase = "position",
        sync = 0,
        attacker = attacker,
        tuning = tuning or {},
        positioned = not attacker,
        ready = false,
        ownRafts = ownRafts,
        opponentRafts = opponentRafts,
        opponentName = opponentProfile.display_name,
        opponentVIP = opponentProfile.perks and opponentProfile.perks.vip == true or false,
        won = false,
        loadedDice = ownProfile.loaded_dice == true,
        botTier = opponentProfile.bot_tier or 2,
        initialBotBP = BattleRules.combatBP(opponentRafts),
        roundsFought = 0,
    }
end

function BattleRules.startPackets(battle)
    return {
        packet("gs_start_battle", {
            attacker = battle.attacker,
            whole_fleet = battle.whole == true,
            boss = battle.boss == true,
            snapshot = battle.snapshot == true,
        }),
        packet("gs_opponent", {
            player_object = {
                display_name = battle.opponentName,
                vip = battle.opponentVIP,
                rafts = battle.opponentRafts,
            },
        }),
    }
end

-- BattleDiceSlider.xml: maxBPRisk / numBPPerDie (2), bounded by
-- getMaxTotalDice and clamped to at least one. The native stance-specific
-- total-dice function reads separate attack/defend configuration keys.

local function maxDice(rafts, cap)
    local bp = 0
    for _, raft in rafts do
        if raft.state ~= 2 then
            bp += math.max(0, raft.current_bp or 0)
            for _, part in raft.components or {} do
                if part.state ~= 2 then
                    bp += math.max(0, part.current_bp or 0)
                end
            end
        end
    end
    return math.max(1, math.min(math.floor(bp / 2), cap or 8, 8))
end

function BattleRules.maxDice(battle)
    local cap = battle.attacker and battle.tuning.BATTLE_MAX_ATTACK_DICE
        or battle.tuning.BATTLE_MAX_DEFEND_DICE
    return maxDice(battle.ownRafts, cap)
end

function BattleRules.apply(battle, command, parameters, rollDice, rollPercent)
    if command == "gs_battle_retreat" then
        -- Retreat is an exit, not a combat mutation. A stale dice sync cannot trap a player.
        if battle.phase == "over" then
            return false, "Collect battle result first"
        end
        return true, { packet(command) }, "end"
    end

    if command == "gs_battle_plunder" then
        if battle.phase ~= "over" then
            return false, "Battle is not over"
        end
        return true, { packet(command) }, "plunder"
    end

    if parameters.sync_counter ~= battle.sync then
        return false, "Battle out of sync"
    end

    if command == "gs_battle_position" then
        if battle.phase ~= "position" or not battle.attacker or battle.positioned then
            return false, "Invalid battle phase"
        end

        local x, y = parameters.attack_x, parameters.attack_y
        if not integer(x, -12, 12) or not integer(y, -12, 12) then
            return false, "Invalid battle position"
        end

        if battle.fairFight then
            local collision, wreckage, contact = false, false, false
            for _, a in battle.ownRafts do
                for _, b in battle.opponentRafts do
                    local d = math.abs((a.pos_x or 0) + x - (b.pos_x or 0))
                        + math.abs((a.pos_y or 0) + y - (b.pos_y or 0))
                    if d == 0 then
                        collision = true
                    end
                    if d == 1 and a.state ~= 2 then
                        if b.state == 2 then
                            wreckage = true
                        else
                            contact = true
                        end
                    end
                end
            end
            if collision or not contact then
                return false, "Invalid attack position"
            end
        end
        battle.positioned = true
        local response = packet(
            command,
            { sync_counter = battle.sync, attack_position_okay = true, attack_x = x, attack_y = y }
        )
        battle.sync += 1
        return true, { response }
    elseif command == "gs_battle_select_raft" then
        if battle.phase ~= "position" or not battle.positioned then
            return false, "Invalid battle phase"
        end

        local ownId = parameters.own_raft
            or (battle.attacker and parameters.attack_raft or parameters.defend_raft)
        local ownRaft = findRaft(battle.ownRafts, ownId)
        if battle.whole then
            for _, candidate in battle.ownRafts do
                if combatRaft(candidate) then
                    ownRaft = candidate
                    break
                end
            end
        end
        local opponentRaft
        for _, candidate in battle.opponentRafts do
            if findRaft(battle.opponentRafts, candidate.user_raft_id) then
                if
                    not opponentRaft
                    or candidate.current_bp > opponentRaft.current_bp
                    or (
                        candidate.current_bp == opponentRaft.current_bp
                        and candidate.user_raft_id < opponentRaft.user_raft_id
                    )
                then
                    opponentRaft = candidate
                end
            end
        end

        if not ownRaft or not opponentRaft then
            return false, "Invalid raft selection"
        end

        battle.ownRaft = ownRaft
        battle.opponentRaft = opponentRaft
        battle.phase = "fight"
        battle.ready = false

        local response = packet(command, {
            sync_counter = battle.sync,
            attack_raft = battle.attacker and ownRaft.user_raft_id or opponentRaft.user_raft_id,
            defend_raft = battle.attacker and opponentRaft.user_raft_id or ownRaft.user_raft_id,
        })
        battle.sync += 1
        return true, { response }
    elseif command == "gs_battle_client_ready" then
        if battle.phase ~= "fight" or battle.ready then
            return false, "Invalid ready state"
        end

        battle.ready = true
        return true, { packet(command, { sync_counter = battle.sync }) }
    elseif command == "gs_battle_attack" or command == "gs_battle_defend" then
        if
            battle.phase ~= "fight"
            or not battle.ready
            or battle.attacker ~= (command == "gs_battle_attack")
        then
            return false, "Invalid battle stance"
        end

        local count = battle.attacker and parameters.attack_dice or parameters.defend_dice
        if not integer(count, 1, BattleRules.maxDice(battle)) then
            return false, "Invalid dice count"
        end

        local botCount = count
        if battle.bot then
            local cap = battle.attacker and battle.tuning.BATTLE_MAX_DEFEND_DICE
                or battle.tuning.BATTLE_MAX_ATTACK_DICE
            botCount = Combat.botDice(
                battle.whole and battle.opponentRafts or { battle.opponentRaft },
                battle.whole and battle.ownRafts or { battle.ownRaft },
                maxDice(battle.opponentRafts, cap),
                battle.botTier,
                rollDice
            )
        end
        local attackCount, defendCount =
            battle.attacker and count or botCount, battle.attacker and botCount or count
        local results, attackDamage, defenseDamage = Combat.rollPools(
            attackCount,
            defendCount,
            function()
                return battle.loadedDice and battle.attacker and 6 or rollDice()
            end,
            function()
                return battle.loadedDice and not battle.attacker and 6 or rollDice()
            end
        )
        local damage = battle.attacker and attackDamage or defenseDamage
        local counterDamage = battle.attacker and defenseDamage or attackDamage

        local target = battle.opponentRaft
        local componentTargets = {}
        local function hit(raft, amount)
            local remaining = amount
            if battle.fairFight then
                local parts = table.clone(raft.components)
                table.sort(parts, function(a, b)
                    if battle.tuning.BATTLE_DAMAGE_PER_PIP then
                        local function weapon(p)
                            local id = p.component_id
                            return id
                                and (
                                    id == 2
                                    or id == 4
                                    or (id >= 6 and id <= 38 and id ~= 13 and id ~= 14)
                                )
                        end
                        if not not weapon(a) ~= not not weapon(b) then
                            return weapon(a) == true
                        end
                    end
                    return a.user_raft_component_id < b.user_raft_component_id
                end)
                for _, part in parts do
                    if remaining <= 0 then
                        break
                    end
                    if part.state ~= 0 or part.current_bp <= 0 then
                        continue
                    end
                    local n = math.min(remaining, part.current_bp)
                    remaining -= n
                    part.current_bp -= n
                    if part.current_bp == 0 then
                        part.state = 2
                    end
                    table.insert(componentTargets, {
                        user_raft = raft.user_raft_id,
                        user_raft_component_id = part.user_raft_component_id,
                        current_bp = part.current_bp,
                        state = part.state,
                    })
                end
            end
            raft.current_bp = math.max(0, raft.current_bp - remaining)
            if raft.current_bp == 0 then
                raft.state = 2
            end
        end
        local damagePerPip = battle.tuning.BATTLE_DAMAGE_PER_PIP or 10
        if battle.whole then
            local updates = {}
            for _, fleet in { battle.ownRafts, battle.opponentRafts } do
                local amount = (fleet == battle.ownRafts and counterDamage or damage) * damagePerPip
                for _, raft in fleet do
                    if Combat.isExposed(raft) then
                        hit(raft, amount)
                        table.insert(updates, {
                            user_raft_id = raft.user_raft_id,
                            current_bp = raft.current_bp,
                            state = raft.state,
                        })
                    end
                end
            end
            results[1].target_rafts = updates
        else
            hit(target, (battle.fairFight and damage or math.max(1, damage)) * damagePerPip)
            if battle.fairFight and counterDamage > 0 then
                local own = battle.ownRaft
                hit(own, counterDamage * damagePerPip)
                results[1].other_target_raft = {
                    user_raft_id = own.user_raft_id,
                    current_bp = own.current_bp,
                    state = own.state,
                }
            end
        end
        results[1].target_components = componentTargets
        results[1].target_component = componentTargets[1]

        results[1].target_raft = {
            user_raft_id = target.user_raft_id,
            current_bp = target.current_bp,
            state = target.state,
        }

        local responses = { packet(command, { sync_counter = battle.sync, results = results }) }
        battle.ready = false
        battle.sync += 1

        if battle.whole or not combatRaft(target) or not combatRaft(battle.ownRaft) then
            local ownAlive, enemyAlive = false, false
            for _, raft in battle.ownRafts do
                if combatRaft(raft) then
                    ownAlive = true
                end
            end
            for _, raft in battle.opponentRafts do
                if combatRaft(raft) then
                    enemyAlive = true
                end
            end
            if not battle.fairFight or not ownAlive or not enemyAlive then
                battle.phase = "over"
                battle.won = enemyAlive == false and ownAlive or not battle.fairFight
                table.insert(
                    responses,
                    packet(
                        "gs_battle_over",
                        { winner = battle.won, draw = not ownAlive and not enemyAlive }
                    )
                )
            elseif not battle.whole then
                responses[1].data.reselect = true
                battle.phase = "position"
                battle.positioned = true
                battle.ownRaft = nil
                battle.opponentRaft = nil
            end
        end

        battle.roundsFought = (battle.roundsFought or 0) + 1
        local chance = BattleRules.forfeitChance(battle)
        if chance > 0 and rollPercent and rollPercent() <= chance then
            battle.phase = "over"
            battle.won = true
            responses[1].data.reselect = nil
            table.insert(
                responses,
                packet("gs_battle_over", { winner = true, draw = false, forfeit = true })
            )
        end

        return true, responses
    end

    return false, "Unsupported battle command"
end

return BattleRules
