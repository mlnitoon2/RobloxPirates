local NativeEconomy = require("../src/Server/NativeEconomy")
local Live = require("../src/Server/LiveBattleRules")
local Snapshot = require("../src/Server/BattleRules")

-- Synthetic tuning values solely for arithmetic verification.
local recipe = {
    material_1 = 2,
    material_1_amount = 11,
    material_2 = 9,
    material_2_amount = 20,
    material_4 = 2,
    material_4_amount = 13,
}
local tuning = {
    REPAIR_RATE_0 = 50,
    REPAIR_RATE_RAFT = 25,
    REPAIR_RATE_2 = 20,
    RECOVER_RATE_0 = 25,
    RECOVER_RATE_RAFT = 50,
    RECOVER_RATE_2 = 10,
}
local repair = assert(NativeEconomy.quote(recipe, tuning, "repair"))
assert(repair[2] == 8 and repair[9] == 5)
local salvage = assert(NativeEconomy.quote(recipe, tuning, "salvage"))
assert(salvage[2] == 4 and salvage[9] == 10)
assert(NativeEconomy.quote(recipe, {}, "repair") == nil)
local profile = {
    display_name = "Test",
    rafts = { { user_raft_id = 1, current_bp = 100, state = 0, components = {} } },
}
local caps = { BATTLE_MAX_ATTACK_DICE = 6, BATTLE_MAX_DEFEND_DICE = 3 }
local match = Live.new(profile, profile, caps)
assert(Live.maxDice(match, 1) == 6 and Live.maxDice(match, 2) == 3)
assert(Snapshot.maxDice(Snapshot.new(profile, profile, true, caps)) == 6)
assert(Snapshot.maxDice(Snapshot.new(profile, profile, false, caps)) == 3)
print("Native economy quote arithmetic and stance-specific dice limits passed")
