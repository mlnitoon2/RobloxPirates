local Rules = require("../src/Server/LiveBattleRules")
local function profile(rafts)
    return { rafts = rafts }
end
local function raft(id, x, y, state)
    return {
        user_raft_id = id,
        pos_x = x,
        pos_y = y,
        state = state,
        current_bp = state == 2 and 0 or 100,
        components = {},
    }
end
local match =
    Rules.new(profile({ raft(1, 0, 0, 0) }), profile({ raft(1, 0, 0, 0), raft(2, 2, 0, 2) }))
assert(not Rules.position(match, 0, 0))
assert(not Rules.placement(match, 3, 0))
local okay, adjacent = Rules.placement(match, 1, 0)
assert(okay and adjacent[1][1] and adjacent[2][2])
assert(Rules.position(match, 1, 0))
print("Fleet positioning tests passed")
