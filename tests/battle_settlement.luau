local Settlement = require("../src/Server/BattleSettlement")
local LiveRules = require("../src/Server/LiveBattleRules")

local function profile(id)
    return {
        revision = 0,
        materials = { ["4"] = 100 },
        rafts = { { user_raft_id = id, current_bp = 50, state = 0, components = {} } },
    }
end

local own, enemy = profile(17), profile(17)
local match = LiveRules.new(own, enemy)
assert(LiveRules.position(match, 1, 0) and LiveRules.select(match, 1, 2))
assert(LiveRules.ready(match, 1) and LiveRules.ready(match, 2))
assert(LiveRules.submit(match, 1, 1, function()
    return 6
end))
local i = 0
assert(LiveRules.submit(match, 2, 1, function()
    i += 1
    return i == 1 and 6 or 1
end))
assert(LiveRules.damageForSide(match, 2)[1].id == 17)
local ok, changed, gold =
    Settlement.apply(own, "match", match.sync, LiveRules.damageForSide(match, 1), 25, 100)
assert(ok and changed and gold == 25 and own.materials["4"] == 125)
assert(Settlement.apply(enemy, "match", match.sync, LiveRules.damageForSide(match, 2), 0, 100))
assert(enemy.rafts[1].current_bp == 0 and enemy.rafts[1].state == 2)
local accepted, modified =
    Settlement.apply(own, "match", match.sync, LiveRules.damageForSide(match, 1), 25, 100)
assert(accepted and not modified and own.materials["4"] == 125 and own.revision == 1)
assert(not Settlement.apply(own, "new", 1, { { id = 99, bp = 0 } }, 25, 100))
assert(own.materials["4"] == 125)
own.materials["4"] = 2147483646
local _, _, capped = Settlement.apply(own, "new", 1, { { id = 17, bp = 10 } }, 25, 200)
assert(capped == 1 and own.materials["4"] == 2147483647 and own.rafts[1].current_bp == 10)
print("Battle persistence and idempotency tests passed")

local untouched = profile(17)
assert(not Settlement.apply(untouched, "duplicate", 1, {
    { id = 17, bp = 10 },
    { id = 17, bp = 20 },
}, 25, 100))
assert(not Settlement.apply(untouched, "fractional", 1, { { id = 17, bp = 1.5 } }, 25, 100))
assert(not Settlement.apply(untouched, "nan", 1, { { id = 17, bp = 0 / 0 } }, 25, 100))
assert(not Settlement.apply(untouched, "material", 1, {}, 25, 100, { ["2"] = 0.5 }))
assert(untouched.rafts[1].current_bp == 50 and untouched.materials["4"] == 100)
assert(untouched.revision == 0 and untouched.battle_receipt == nil)
print("Invalid settlement inputs leave the persistent profile unchanged")
