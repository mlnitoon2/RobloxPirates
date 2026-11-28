local LiveBattleRules = {}
local Combat = if script then require(script.Parent.BattleCombat) else require("./BattleCombat")

-- Combat sessions contain only public raft data. IDs are unique within a
-- match even when both persistent profiles use the same local object IDs.

local function copyFleet(profile, nextId)
    local fleet = {
        display_name = profile.display_name,
        vip = profile.perks and profile.perks.vip == true or false,
        rafts = {},
    }
    local originalIds = {}

    for _, raft in profile.rafts do
        nextId += 1
        local copy = table.clone(raft)
        originalIds[nextId] = raft.user_raft_id
        copy.user_raft_id = nextId
        copy.components = {}

        for _, component in raft.components do
            table.insert(copy.components, table.clone(component))
        end

        table.insert(fleet.rafts, copy)
    end

    return fleet, nextId, originalIds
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

LiveBattleRules.combatRaft = combatRaft

local function findRaft(fleet, id)
    for _, raft in fleet.rafts do
        if raft.user_raft_id == id and combatRaft(raft) then
            return raft
        end
    end
end

function LiveBattleRules.new(attackerProfile, defenderProfile, tuning)
    local attackFleet, nextId, attackIds = copyFleet(attackerProfile, 0)
    local defenseFleet, _, defenseIds = copyFleet(defenderProfile, nextId)

    return {
        fleets = { attackFleet, defenseFleet },
        originalIds = { attackIds, defenseIds },
        whole = attackerProfile.world
                and defenderProfile.world
                and attackerProfile.world.fleet_battle == true
                and defenderProfile.world.fleet_battle == true
            or false,
        phase = "position",
        sync = 0,
        attackSide = 1,
        tuning = tuning or {},
        confirmSwap = false,
        ready = {},
        submissions = {},
    }
end

function LiveBattleRules.placement(match, x, y)
    local adjacent = { {}, {} }
    local wreckage = false
    local contact = false
    for _, own in match.fleets[1].rafts do
        for _, enemy in match.fleets[2].rafts do
            local distance = math.abs((own.pos_x or 0) + x - (enemy.pos_x or 0))
                + math.abs((own.pos_y or 0) + y - (enemy.pos_y or 0))
            if distance == 0 then
                return false, adjacent
            end
            if distance == 1 and own.state ~= 2 then
                if enemy.state ~= 2 then
                    contact = true
                    adjacent[1][own.user_raft_id] = true
                    adjacent[2][enemy.user_raft_id] = true
                else
                    wreckage = true
                end
            end
        end
    end
    return #match.fleets[1].rafts > 0 and #match.fleets[2].rafts > 0 and (not wreckage or contact),
        adjacent
end

function LiveBattleRules.position(match, x, y)
    if
        match.phase ~= "position"
        or type(x) ~= "number"
        or type(y) ~= "number"
        or x % 1 ~= 0
        or y % 1 ~= 0
        or math.abs(x) > 12
        or math.abs(y) > 12
    then
        return false
    end

    local allowed, adjacent = LiveBattleRules.placement(match, x, y)
    if not allowed then
        return false
    end
    match.adjacent = adjacent
    match.position = { x = x, y = y }
    match.phase = "select"
    match.sync += 1
    return true
end

function LiveBattleRules.select(match, attackId, defenseId)
    if match.phase ~= "select" then
        return false
    end

    local attacker = findRaft(match.fleets[match.attackSide], attackId)
    local defender = findRaft(match.fleets[3 - match.attackSide], defenseId)
    if not attacker or not defender then
        return false
    end

    match.targets = {}
    match.targets[match.attackSide] = attacker
    match.targets[3 - match.attackSide] = defender
    match.phase = "fight"
    match.raftPicks = nil
    match.sync += 1
    return true
end

-- Each participant can submit only a raft from their own fleet.

function LiveBattleRules.selectOwn(match, side, id)
    if
        match.phase ~= "select"
        or (side ~= 1 and side ~= 2)
        or not findRaft(match.fleets[side], id)
    then
        return false
    end
    if match.whole then
        for _, r in match.fleets[side].rafts do
            if combatRaft(r) then
                id = r.user_raft_id
                break
            end
        end
    end
    match.raftPicks = match.raftPicks or {}
    if match.raftPicks[side] then
        return false
    end
    match.raftPicks[side] = id
    if not match.raftPicks[3 - side] then
        return true, false
    end
    local attack, defend = match.raftPicks[match.attackSide], match.raftPicks[3 - match.attackSide]
    return LiveBattleRules.select(match, attack, defend), true, attack, defend
end

function LiveBattleRules.ready(match, side, confirm)
    if match.phase ~= "fight" or match.ready[side] then
        return false
    end
    if
        match.confirmSwap
        and (not match.retaliationSide or side == match.retaliationSide)
        and confirm ~= true
    then
        return false
    end
    match.ready[side] = true
    if match.retaliationSide == side then
        match.retaliationAccepted = true
    end
    return true
end

local function findOperational(raft, id)
    for _, component in raft.components do
        if
            component.user_raft_component_id == id
            and component.state == 0
            and component.current_bp > 0
        then
            return component
        end
    end
end

local function isWeapon(component)
    local id = component.component_id
    return id == 2
        or id == 4
        or (type(id) == "number" and id >= 6 and id <= 39 and id ~= 13 and id ~= 14 and id ~= 39)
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

function LiveBattleRules.maxDice(match, side)
    local cap = side == match.attackSide and match.tuning.BATTLE_MAX_ATTACK_DICE
        or match.tuning.BATTLE_MAX_DEFEND_DICE
    return maxDice(match.fleets[side].rafts, cap)
end

function LiveBattleRules.submit(match, side, count, roll, weaponId, targetId)
    if
        match.phase ~= "fight"
        or (match.retaliationSide ~= nil and not match.retaliationAccepted)
        or not match.ready[side]
        or match.submissions[side]
        or type(count) ~= "number"
        or count % 1 ~= 0
        or count < 1
        or count > LiveBattleRules.maxDice(match, side)
    then
        return false
    end

    local own, enemy = match.targets[side], match.targets[3 - side]
    if match.whole then
        weaponId, targetId = nil, nil
    end
    local weapon
    if weaponId and weaponId ~= 0 then
        weapon = findOperational(own, weaponId)
        if not weapon or not isWeapon(weapon) then
            return false
        end
    else
        for _, component in own.components do
            if
                component.state == 0
                and component.current_bp > 0
                and isWeapon(component)
                and (not weapon or component.user_raft_component_id < weapon.user_raft_component_id)
            then
                weapon = component
            end
        end
    end
    if targetId and targetId ~= 0 and not findOperational(enemy, targetId) then
        return false
    end

    match.selections = match.selections or {}
    match.selections[side] =
        { weapon = weapon and weapon.user_raft_component_id or 0, target = targetId or 0 }
    match.submissions[side] = count
    if not match.submissions[1] or not match.submissions[2] then
        return true
    end

    local damagePerPip = match.tuning.BATTLE_DAMAGE_PER_PIP or 10
    local attackingSide = match.attackSide
    local defendingSide = 3 - attackingSide
    local results, attackDamage, defenseDamage = Combat.rollPools(
        match.submissions[attackingSide],
        match.submissions[defendingSide],
        roll,
        roll
    )
    local damage = {}
    damage[attackingSide] = defenseDamage * damagePerPip
    damage[defendingSide] = attackDamage * damagePerPip

    local targets = {}
    local componentTargets = {}

    local fleetUpdates = {}
    for sideIndex, selected in match.targets do
        local affected = match.whole and match.fleets[sideIndex].rafts or { selected }
        for _, raft in affected do
            if match.whole and not Combat.isExposed(raft) then
                continue
            end
            -- Provisional allocation: operational components absorb damage first.
            -- Stable original component IDs determine the order, never client input.
            local remaining = damage[sideIndex]
            local components = table.clone(raft.components)
            local preferred = match.selections[3 - sideIndex].target
            table.sort(components, function(left, right)
                if left.user_raft_component_id == preferred then
                    return right.user_raft_component_id ~= preferred
                end
                if right.user_raft_component_id == preferred then
                    return false
                end
                if match.tuning.BATTLE_DAMAGE_PER_PIP and isWeapon(left) ~= isWeapon(right) then
                    return isWeapon(left)
                end
                return left.user_raft_component_id < right.user_raft_component_id
            end)
            for _, component in components do
                if remaining <= 0 then
                    break
                end
                if component.state ~= 0 or component.current_bp <= 0 then
                    continue
                end
                local absorbed = math.min(component.current_bp, remaining)
                component.current_bp -= absorbed
                remaining -= absorbed
                if component.current_bp == 0 then
                    component.state = 2
                end
                table.insert(componentTargets, {
                    user_raft = raft.user_raft_id,
                    user_raft_component_id = component.user_raft_component_id,
                    current_bp = component.current_bp,
                    state = component.state,
                })
            end
            raft.current_bp = math.max(0, raft.current_bp - remaining)
            if raft.current_bp == 0 then
                raft.state = 2
            end
            local update = {
                user_raft_id = raft.user_raft_id,
                current_bp = raft.current_bp,
                state = raft.state,
            }
            if match.whole then
                table.insert(fleetUpdates, update)
            end
            if selected == raft then
                targets[sideIndex] = update
            end
        end
    end

    results[1].attack_component_id = match.selections[attackingSide].weapon
    results[1].defend_component_id = match.selections[defendingSide].weapon
    if match.whole then
        results[1].target_rafts = fleetUpdates
    end
    results[1].target_raft = targets[defendingSide]
    results[1].other_target_raft = targets[attackingSide]
    results[1].target_components = componentTargets
    results[1].target_component = componentTargets[1]

    if match.whole or not combatRaft(match.targets[1]) or not combatRaft(match.targets[2]) then
        -- The original client returns to positioning after a selected raft
        -- is destroyed. Fleet exhaustion is a provisional live-server rule.
        local alive = { false, false }
        for sideIndex, fleet in match.fleets do
            for _, raft in fleet.rafts do
                if combatRaft(raft) then
                    alive[sideIndex] = true
                    break
                end
            end
        end
        if alive[1] and alive[2] then
            if not match.whole then
                match.phase = "select"
            end
        else
            match.phase = "over"
            match.winner = alive[1] == alive[2] and 0 or (alive[1] and 1 or 2)
        end
    end

    match.ready = {}
    match.submissions = {}
    match.selections = {}
    match.sync += 1
    return true, results
end

-- Original client protocol supports gs_swap_stance. Its retaliation trigger
-- remains unresolved; ordinary rounds do not automatically reverse roles.

function LiveBattleRules.swapStance(match)
    if match.phase ~= "fight" or next(match.ready) or next(match.submissions) then
        return false
    end
    match.attackSide = 3 - match.attackSide
    match.confirmSwap = true
    match.sync += 1
    return true
end

-- The original popup offers retaliation on enemy retreat. One offer per encounter is provisional.

function LiveBattleRules.offerRetaliation(match, side)
    if match.phase ~= "fight" or match.attackSide ~= side or match.retaliationSide then
        return false
    end
    match.ready = {}
    match.submissions = {}
    match.selections = {}
    if not LiveBattleRules.swapStance(match) then
        return false
    end
    match.retaliationSide = match.attackSide
    match.retaliationAccepted = false
    return true
end

function LiveBattleRules.damageForSide(match, side)
    local output = {}
    local rafts = match.whole and match.fleets[side].rafts or { match.targets[side] }
    for _, target in rafts do
        local components = {}
        for _, component in target.components do
            table.insert(
                components,
                { id = component.user_raft_component_id, bp = component.current_bp }
            )
        end
        table.insert(output, {
            id = match.originalIds[side][target.user_raft_id],
            bp = target.current_bp,
            components = components,
        })
    end
    return output
end

return LiveBattleRules
