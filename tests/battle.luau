local Battle = require("../src/Pirates/BattleModeState")
local last
local b = Battle.new(function(cmd, p)
    last = { cmd = cmd, p = p }
    return true
end)
b:handle("gs_start_battle", { attacker = true })
b:handle("gs_opponent", {})
assert(b:position(1, 2) and last.p.sync_counter == 0)
b:handle("gs_battle_position", { sync_counter = 0, attack_position_okay = true })
assert(b.sync == 1 and b:selectRafts(1, 2))
b:handle("gs_battle_select_raft", { sync_counter = 1, attack_raft = 1, defend_raft = 2 })
assert(b.phase == "Fighting" and b:ready(false))
b:handle("gs_battle_client_ready", { sync_counter = 2 })
assert(b:dice(3) and last.p.attack_dice == 3)
b:handle(
    "gs_battle_attack",
    { sync_counter = 2, results = { { attack_roll = 6, defense_roll = 3 } } }
)
assert(b.sync == 3 and b.animationRemaining == 2.5 and not b:ready(false))
b:tick(2.5)
assert(b:ready(false))
b:handle("gs_battle_client_ready", { sync_counter = 8 })
assert(b.phase == "Desynced")
print("Battle protocol tests passed")
