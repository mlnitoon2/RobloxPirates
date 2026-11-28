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

local automatic = Battle.new(function()
    return true
end)
automatic.phase = "Fighting"
automatic.needReady = true
assert(automatic:setAutoAttack(true))
assert(automatic:nextAutoAction(8) == "ready")
automatic.needReady = false
local action, count = automatic:nextAutoAction(3)
assert(action == "dice" and count == 3)
automatic.pending = "gs_battle_attack"
assert(automatic:nextAutoAction(8) == nil)
automatic.pending = nil
automatic.animationRemaining = 1
assert(automatic:nextAutoAction(8) == nil)
automatic.animationRemaining = 0
automatic.pendingSwap = {}
assert(automatic:nextAutoAction(8) == nil and not automatic.autoAttack)
print("Native automatic attack gating tests passed")

-- An acknowledgement may arrive while a remote invocation is still yielding.
local RacingBattle = require("../src/Pirates/BattleModeState")
local race
race = RacingBattle.new(function(command)
    if command == "gs_battle_client_ready" then
        race:handle(command, { sync_counter = race.sync })
        race.pending = "gs_battle_attack"
        race.actionGeneration += 1
        return false
    end
    return true
end)
race.phase, race.needReady = "Fighting", true
assert(race:ready(false))
assert(race.pending == "gs_battle_attack" and not race.needReady)
print("Delayed response cannot clear newer battle action passed")

local delay = Battle.new(function()
    return true
end)
delay.phase = "Fighting"
delay.autoAttack = true
delay.animationRemaining = 2.5
delay.autoWait = 1.75
delay:tick(2.5)
assert(delay:nextAutoAction(8) == nil and delay.autoWait == 1.75)
delay:tick(1.75)
assert(delay:nextAutoAction(8) == "dice")
print("Auto roll intermission passed")
