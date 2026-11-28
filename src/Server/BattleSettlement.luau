local BattleSettlement = {}

local MAX_BALANCE = 2147483647

-- Only one active battle per profile. Retain the last applied operation so
-- retrying an interrupted round never credits the winner twice.

function BattleSettlement.apply(profile, matchId, round, changes, gold, now, materials)
    local receipt = profile.battle_receipt
    if receipt and receipt.match_id == matchId and receipt.round >= round then
        return true, false, receipt.gold or 0
    end

    local updates = {}
    local seenRafts = {}
    for _, change in changes do
        if seenRafts[change.id] then
            return false, false, 0
        end
        seenRafts[change.id] = true
        local target
        for _, raft in profile.rafts do
            if raft.user_raft_id == change.id then
                target = raft
                break
            end
        end
        if
            not target
            or type(change.bp) ~= "number"
            or change.bp % 1 ~= 0
            or change.bp < 0
            or change.bp > target.current_bp
        then
            return false, false, 0
        end
        table.insert(updates, { target = target, change = change })
        local seen = {}
        for _, partChange in change.components or {} do
            local part
            for _, component in target.components do
                if component.user_raft_component_id == partChange.id then
                    part = component
                    break
                end
            end
            if
                not part
                or seen[partChange.id]
                or type(partChange.bp) ~= "number"
                or partChange.bp % 1 ~= 0
                or partChange.bp < 0
                or partChange.bp > part.current_bp
            then
                return false, false, 0
            end
            seen[partChange.id] = true
            table.insert(updates, { target = part, change = partChange })
        end
    end

    for key, delta in materials or {} do
        if type(delta) ~= "number" or delta % 1 ~= 0 then
            return false, false, 0
        end
        local amount = (profile.materials[key] or 0) + delta
        if amount < 0 or amount > MAX_BALANCE then
            return false, false, 0
        end
    end

    for _, update in updates do
        update.target.current_bp = update.change.bp
        update.target.state = update.change.bp == 0 and 2 or update.target.state
    end

    for key, delta in materials or {} do
        profile.materials[key] = (profile.materials[key] or 0) + delta
    end
    local balance = profile.materials["4"] or 0
    -- Preserve damage even when the wallet is already full.
    local awarded = math.clamp(gold, 0, math.max(0, MAX_BALANCE - balance))
    profile.materials["4"] = balance + awarded
    profile.battle_receipt = { match_id = matchId, round = round, gold = awarded }
    if gold > 0 then
        profile.last_live_reward_at = now
    end
    profile.revision = (profile.revision or 0) + 1

    return true, true, awarded
end

return BattleSettlement
