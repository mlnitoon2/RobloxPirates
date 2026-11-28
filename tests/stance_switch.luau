local Rules = require("../src/Server/LiveBattleRules")
local Battle = require("../src/Pirates/BattleModeState")
local function profile()
    return { rafts = { { user_raft_id = 5, current_bp = 200, state = 0, components = {} } } }
end
local match = Rules.new(profile(), profile())
assert(Rules.position(match, 1, 0) and Rules.select(match, 1, 2))
assert(Rules.ready(match, 1) and Rules.ready(match, 2))
assert(Rules.submit(match, 1, 1, function()
    return 6
end))
local i = 0
local function roll()
    i += 1
    return i % 2 == 1 and 6 or 1
end
local ok, rows = Rules.submit(match, 2, 1, roll)
assert(ok and rows[1].target_raft.user_raft_id == 2 and match.targets[2].current_bp == 150)
local oldSync = match.sync
assert(Rules.swapStance(match) and match.attackSide == 2 and match.sync == oldSync + 1)
assert(not Rules.ready(match, 1, false))
assert(Rules.ready(match, 1, true) and Rules.ready(match, 2, true))
assert(Rules.submit(match, 1, 1, roll))
ok, rows = Rules.submit(match, 2, 1, roll)
assert(ok and rows[1].target_raft.user_raft_id == 1 and match.targets[1].current_bp == 150)
assert(match.targets[2].current_bp == 150)
local b = Battle.new(function()
    return true
end)
b:handle("gs_start_battle", { attacker = true })
b:handle("gs_opponent", {})
b:handle("gs_battle_position", { sync_counter = 0, attack_position_okay = true })
b:handle("gs_battle_select_raft", { sync_counter = 1, attack_raft = 1, defend_raft = 2 })
b:handle(
    "gs_battle_attack",
    { sync_counter = 2, results = { { attack_roll = 6, defense_roll = 1 } } }
)
b:handle("gs_swap_stance", { sync_counter = 3, attacker = false })
assert(b.attacker and b.pendingSwap)
b:tick(3)
assert(not b.attacker and b.swap and b.sync == 4 and b.ownRaft == 1 and b.enemyRaft == 2)
print("Stance switching and stable profile ownership tests passed")

local weak = Rules.new(
    {
        rafts = {
            {
                user_raft_id = 1,
                current_bp = 5,
                state = 0,
                components = { { user_raft_component_id = 4, current_bp = 100, state = 2 } },
            },
        },
    },
    profile()
)
assert(Rules.maxDice(weak, 1) == 2)
assert(Rules.position(weak, 1, 0) and Rules.select(weak, 1, 2))
assert(Rules.ready(weak, 1))
assert(not Rules.submit(weak, 1, 3, function()
    return 6
end))
assert(Rules.submit(weak, 1, 2, function()
    return 6
end))
print("Native dice BP-risk limit tests passed")
