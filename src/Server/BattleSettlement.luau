local BattleSettlement = {}

local MAX_BALANCE = 2147483647

-- Only one active battle per profile. Retain the last applied operation so
-- retrying an interrupted round never credits the winner twice.

function BattleSettlement.apply(profile, matchId, round, changes, gold, now)
    local receipt = profile.battle_receipt
    if receipt and receipt.match_id == matchId and receipt.round >= round then
        return true, false, receipt.gold or 0
    end

    local updates = {}
    for _, change in changes do
        local target
        for _, raft in profile.rafts do
            if raft.user_raft_id == change.id then
                target = raft
                break
            end
        end
        if not target or change.bp < 0 or change.bp > target.current_bp then
            return false, false, 0
        end
        table.insert(updates, { target = target, change = change })
    end

    for _, update in updates do
        update.target.current_bp = update.change.bp
        update.target.state = update.change.bp == 0 and 2 or update.target.state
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
