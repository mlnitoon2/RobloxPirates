local Rules = require("../src/Server/LiveBattleRules")
local Settlement = require("../src/Server/BattleSettlement")
local Plunder = require("../src/Server/PlunderRules")

local function profile()
    return {
        revision = 0,
        materials = { ["4"] = 100, ["2"] = 1000, ["3"] = 20, ["11"] = 1000 },
        rafts = {
            {
                user_raft_id = 17,
                current_bp = 30,
                state = 0,
                components = { { user_raft_component_id = 19, current_bp = 20, state = 0 } },
            },
        },
    }
end
local own, enemy = profile(), profile()
local match = Rules.new(own, enemy)
assert(Rules.position(match, 1, 0) and Rules.select(match, 1, 2))
assert(Rules.ready(match, 1) and Rules.ready(match, 2))
assert(Rules.submit(match, 1, 1, function()
    return 6
end))
local i = 0
local ok, rows = Rules.submit(match, 2, 1, function()
    i += 1
    return i == 1 and 6 or 1
end)
assert(ok and match.winner == 1 and rows[1].target_components[1].current_bp == 0)
assert(enemy.rafts[1].components[1].current_bp == 20)
local credit, debit = Plunder.plan(own, enemy)
assert(credit["2"] == 25 and credit["3"] == 1 and credit["11"] == nil)
assert(Settlement.apply(enemy, "battle", 3, Rules.damageForSide(match, 2), 0, 100, debit))
assert(
    enemy.rafts[1].state == 2
        and enemy.rafts[1].components[1].state == 2
        and enemy.materials["2"] == 975
)
assert(Settlement.apply(own, "battle", 3, Rules.damageForSide(match, 1), 25, 100, credit))
assert(own.materials["2"] == 1025 and own.materials["4"] == 125)
assert(Settlement.apply(own, "battle", 3, Rules.damageForSide(match, 1), 25, 100, credit))
assert(own.materials["2"] == 1025 and own.materials["4"] == 125)
assert(
    not Settlement.apply(
        own,
        "another",
        1,
        { { id = 17, bp = 0, components = { { id = 999, bp = 0 } } } },
        0,
        200
    )
)
assert(own.rafts[1].current_bp == 30)
print("Component damage and plunder tests passed")
