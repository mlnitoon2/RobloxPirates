local Rules = require("../src/Server/LiveBattleRules")
local function profile()
    return {
        rafts = {
            {
                user_raft_id = 10,
                current_bp = 100,
                state = 0,
                components = {
                    { user_raft_component_id = 1, component_id = 3, current_bp = 100, state = 0 },
                    { user_raft_component_id = 2, component_id = 6, current_bp = 60, state = 0 },
                    { user_raft_component_id = 3, component_id = 7, current_bp = 50, state = 0 },
                },
            },
        },
    }
end
local match = Rules.new(profile(), profile())
assert(Rules.position(match, 0, 0) and Rules.select(match, 1, 2))
assert(Rules.ready(match, 1) and Rules.ready(match, 2))
assert(not Rules.submit(match, 1, 1, function()
    return 6
end, 1, 3))
assert(not Rules.submit(match, 1, 1, function()
    return 6
end, 2, 99))
assert(Rules.submit(match, 1, 1, function()
    return 6
end, 2, 3))
local i = 0
local ok, results = Rules.submit(match, 2, 1, function()
    i += 1
    return i == 1 and 6 or 1
end, 3, 0)
assert(ok and results[1].attack_component_id == 2 and results[1].defend_component_id == 3)
assert(
    match.targets[2].components[3].current_bp == 0
        and match.targets[2].components[1].current_bp == 100
)
assert(match.targets[2].current_bp == 100)
print("Weapon selection and targeted damage tests passed")
