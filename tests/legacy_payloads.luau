local Legacy = require("../src/Server/LegacyPayloads")
local before = {
    materials = { ["2"] = 10, ["4"] = 100 },
    blueprints = { 1 },
    world = { actions = 9 },
    rafts = {
        {
            user_raft_id = 1,
            state = 0,
            components = {
                { user_raft_component_id = 2, component_id = 3, state = 0 },
            },
        },
    },
    active_dives = { ["1:2"] = 108 },
}
local after =
    { materials = { ["2"] = 15, ["4"] = 75 }, blueprints = { 1, 2 }, world = { actions = 9 } }
local row, changes = Legacy.purchase(before, after, true)
assert(row.result and row.blueprint_id == 2 and #changes == 2)
assert(changes[1].material == 2 and changes[1].amount == 5 and changes[2].amount == -25)
row, changes = Legacy.purchase(before, before, false)
assert(not row.result and row.blueprint_id == 0 and #changes == 0)
local dive =
    Legacy.diveInfo(before, { loot_level = 1, max_depth = 10, material_rich_zone = 0 }, 1, 2, 102)
assert(dive.state == 3 and dive.time_remaining_secs == 6 and dive.time_total_secs == 8)
assert(Legacy.diveInfo(before, { loot_level = 1 }, 1, 99, 102) == nil)
print("Legacy response payload tests passed")
