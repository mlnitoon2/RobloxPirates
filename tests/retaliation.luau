local Rules = require("../src/Server/LiveBattleRules")
local Battle = require("../src/Pirates/BattleModeState")
local profile = { rafts = { { user_raft_id = 1, current_bp = 200, state = 0, components = {} } } }
local match = Rules.new(profile, profile)
assert(Rules.position(match, 1, 0) and Rules.select(match, 1, 2))
assert(Rules.ready(match, 1) and Rules.ready(match, 2))
assert(Rules.submit(match, 1, 1, function()
    return 6
end))
local sync = match.sync
assert(not Rules.offerRetaliation(match, 2))
assert(Rules.offerRetaliation(match, 1))
assert(match.sync == sync + 1 and match.attackSide == 2 and not next(match.submissions))
assert(not Rules.offerRetaliation(match, 2))
assert(not Rules.ready(match, 2, false))
assert(Rules.ready(match, 1, false))
assert(not Rules.submit(match, 1, 1, function()
    return 6
end))
assert(Rules.ready(match, 2, true))
assert(Rules.submit(match, 1, 1, function()
    return 6
end))
local ok, results = Rules.submit(match, 2, 1, function()
    return 6
end)
assert(ok and results and match.targets[1].user_raft_id == 1 and match.targets[2].user_raft_id == 2)
local client = Battle.new(function()
    return true
end)
client.phase = "Fighting"
client.attacker = true
client.pending = "gs_battle_retreat"
client:handle(
    "gs_swap_stance",
    { sync_counter = 0, attacker = false, retaliation_offer = true, can_retaliate = false }
)
client:tick(0)
assert(
    not client.attacker and client.waitingRetaliation and not client.swap and client.pending == nil
)
assert(not client:dice(1))
client:handle("gs_battle_client_ready", { sync_counter = 1, retaliation_confirmed = true })
assert(not client.waitingRetaliation and not client.needReady)
print("Retreat retaliation and cancellation of uncommitted dice passed")

-- The other client may confirm while local dice playback is still active.
local delayed = Battle.new(function()
    return true
end)
delayed.phase = "Fighting"
delayed.attacker = true
delayed.animationRemaining = 2
delayed:handle(
    "gs_swap_stance",
    { sync_counter = 0, attacker = false, retaliation_offer = true, can_retaliate = false }
)
assert(delayed.sync == 1 and delayed.waitingRetaliation)
delayed:handle("gs_battle_client_ready", { sync_counter = 1, retaliation_confirmed = true })
assert(delayed.phase == "Fighting" and not delayed.needReady and not delayed.waitingRetaliation)
assert(not delayed:dice(1))
delayed:tick(2)
assert(delayed:dice(1))
