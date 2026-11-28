local PlunderRules = {}

local MAX_BALANCE = 2147483647
local MAX_PER_MATERIAL = 25
local MATERIAL_IDS = { "1", "2", "3", "5", "6", "7", "8" }

-- Provisional live PvP rule: transfer up to 5% (25 per material) of
-- ordinary salvage. Premium currency, clocks, sonar and raft parts are excluded.

function PlunderRules.plan(winner, loser)
    local credit, debit = {}, {}
    for _, id in MATERIAL_IDS do
        local amount = math.min(
            MAX_PER_MATERIAL,
            math.floor((loser.materials[id] or 0) * 0.05),
            MAX_BALANCE - (winner.materials[id] or 0)
        )
        if amount > 0 then
            credit[id] = amount
            debit[id] = -amount
        end
    end
    return credit, debit
end

return PlunderRules
