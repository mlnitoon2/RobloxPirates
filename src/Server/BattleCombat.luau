-- Revival rules: independent dice pools and opt-in broadside damage.
local Combat = {}

function Combat.isExposed(raft)
    return raft.state == 0 and raft.current_bp > 0 and raft.raft_id ~= 1 and raft.raft_id ~= 41
end

function Combat.botDice(own, enemy, cap, tier, roll)
    local function strength(rafts)
        local bp = 0
        for _, r in rafts do
            if Combat.isExposed(r) then
                for _, p in r.components or {} do
                    local id = p.component_id
                    local armed = id == 2
                        or id == 4
                        or (type(id) == "number" and id >= 6 and id <= 38 and id ~= 13 and id ~= 14)
                    if p.state == 0 and armed then
                        bp += p.current_bp or 0
                    end
                end
            end
        end
        return bp
    end
    local ratio = strength(own) / math.max(1, strength(enemy))
    local fraction =
        math.clamp(0.45 + (tier or 2) * 0.09 + (ratio - 1) * 0.12 + (roll() - 3.5) * 0.045, 0.35, 1)
    return math.clamp(math.round(cap * fraction), 1, cap)
end

function Combat.rollPools(attackCount, defendCount, attackRoll, defendRoll)
    local rows, attackDamage, defenseDamage = {}, 0, 0
    for i = 1, math.max(attackCount, defendCount) do
        local a, d = i <= attackCount, i <= defendCount
        -- Unequal pools are a revival adaptation: unmatched dice face a
        -- neutral three. Excess dice can backfire and are not discarded.
        local av, dv = a and attackRoll() or 3, d and defendRoll() or 3
        attackDamage += math.max(0, av - dv)
        defenseDamage += math.max(0, dv - av)
        rows[i] = { attack_roll = av, defense_roll = dv, attack_active = a, defense_active = d }
    end
    rows[1].attack_count = attackCount
    rows[1].defend_count = defendCount
    return rows, attackDamage, defenseDamage
end

return Combat
