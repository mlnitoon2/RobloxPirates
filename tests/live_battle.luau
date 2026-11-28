local Rules = require("../src/Server/LiveBattleRules")
local first = {
    display_name = "First",
    rafts = {
        { user_raft_id = 1, current_bp = 50, state = 0, components = {} },
    },
}
local second = {
    display_name = "Second",
    rafts = {
        { user_raft_id = 1, current_bp = 50, state = 0, components = {} },
    },
}
local match = Rules.new(first, second)
assert(match.fleets[1].rafts[1].user_raft_id ~= match.fleets[2].rafts[1].user_raft_id)
assert(not Rules.select(match, 1, 2))
assert(Rules.position(match, 0, 0))
assert(Rules.select(match, 1, 2))
assert(not Rules.submit(match, 1, 1, function()
    return 6
end))
assert(Rules.ready(match, 1) and Rules.ready(match, 2))
local ok, results = Rules.submit(match, 1, 1, function()
    error("Must wait for both players")
end)
assert(ok and results == nil)
assert(not Rules.submit(match, 1, 1, function()
    return 6
end))
local index = 0
local accepted, rows = Rules.submit(match, 2, 1, function()
    index += 1
    return index == 1 and 6 or 1
end)
assert(
    accepted and rows[1].target_raft.current_bp == 0 and rows[1].other_target_raft.current_bp == 50
)
assert(match.winner == 1 and match.phase == "over")
assert(second.rafts[1].current_bp == 50)
print("Live battle session tests passed")
