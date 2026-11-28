local Rules = require("../src/Server/Rules")
local DivingGame = require("../src/Pirates/DivingGame")
local function playDive(seed, duration)
    local sim = DivingGame.new(seed, duration)
    local trace = {}
    while not sim.finished do
        local target
        for _, item in sim.items do
            if item.kind == "Gear" and item.y >= sim.y - 20 then
                target = item.x
                break
            end
        end
        if target then
            sim.targetX = target
        end
        table.insert(trace, sim:recordStep())
    end
    return table.concat(trace), sim.gears
end
local data = {
    revision = 0,
    display_name = "",
    rafts = {
        {
            user_raft_id = 1,
            raft_id = 1,
            pos_x = 0,
            pos_y = 0,
            current_bp = 1000,
            state = 0,
            components = {
                {
                    user_raft_component_id = 2,
                    component_id = 3,
                    pos_x = 0,
                    pos_y = 0,
                    current_bp = 1000,
                    state = 0,
                    flipped = 0,
                },
            },
        },
    },
    materials = { ["2"] = 2000, ["3"] = 100, ["4"] = 100, ["9"] = 1 },
    blueprints = { 1 },
    world = { zone = 1, x = 0, y = 0, safe = true, actions = 100, regen_at = 0 },
    quest_index = 0,
    quest_unread = true,
    active_dives = {},
    next_object_id = 1000,
    daring_level = 0,
    daring_finish = 0,
    discoveries = {},
}
local c = Rules.catalogue({
    grid_objects = {
        { object_id = 1, name = "Core", data_string = "0;core.png 0 0 0,0;", battle_points = 1000 },
        {
            object_id = 3,
            name = "Diver",
            data_string = "1;dive.bin 0 0 0,0;",
            battle_points = 1000,
        },
        {
            object_id = 4,
            name = "Sprinkler",
            data_string = "1;gun.bin 0 0 0,1 1,0 1,1 1,2 2,1;",
            battle_points = 1000,
        },
    },
    blueprints = {
        {
            blueprint_id = 1,
            object_id = 4,
            depricated = 0,
            material_1 = 2,
            material_1_amount = 1500,
            material_2 = 3,
            material_2_amount = 100,
            material_3 = 4,
            material_3_amount = 100,
            build_seconds = 0,
        },
    },
    store_items = {},
    zones = {},
    materials = {},
    discoveries = {},
    quests = {},
    map_collision = {},
})
assert(
    Rules.apply(
        data,
        c,
        "gs_build_add",
        { parent_id = 1, object_id = 4, pos_x = 1, pos_y = 1 },
        100
    )
)
assert(data.materials["2"] == 500 and #data.rafts[1].components == 2)
assert(
    not Rules.apply(
        data,
        c,
        "gs_build_add",
        { parent_id = 1, object_id = 4, pos_x = 1, pos_y = 1 },
        100
    )
)
assert(
    not Rules.apply(
        data,
        c,
        "gs_build_update",
        { parent_id = 1, new_parent_id = 1, object_id = 1000, pos_x = 5, pos_y = 5 },
        100
    )
)
local started, diveStart = Rules.apply(data, c, "dive_start", { parent_id = 1, object_id = 2 }, 100)
assert(started)
local trace, gears = playDive(diveStart.seed, diveStart.duration)
assert(gears > 0 and DivingGame.replay(diveStart.seed, diveStart.duration, trace) == gears)
assert(not Rules.apply(data, c, "dive_collect", { parent_id = 1, object_id = 2 }, 107))
assert(
    not Rules.apply(
        data,
        c,
        "dive_collect",
        { parent_id = 1, object_id = 2, trace = "!" .. string.char(0) },
        120
    )
)
local collected, salvage =
    Rules.apply(data, c, "dive_collect", { parent_id = 1, object_id = 2, trace = trace }, 120)
assert(collected and salvage.gears == gears and next(salvage.materials) ~= nil)
assert(not Rules.apply(data, c, "dive_collect", { parent_id = 1, object_id = 2 }, 121))
assert(data.materials["2"] == 500 + (salvage.materials["2"] or 0))
assert(not Rules.apply(data, c, "gs_build_remove", { parent_id = 0, object_id = 1 }, 100))
assert(Rules.apply(data, c, "gs_build_remove", { parent_id = 1, object_id = 1000 }, 100))
print("Authoritative rules tests passed")

local core = data.rafts[1]
core.current_bp = 500
core.components[1].current_bp = 0
core.components[1].state = 2
local gold = data.materials["4"]
local ok, result = Rules.apply(
    data,
    c,
    "gs_build_repair",
    { parent_id = 0, object_id = 1, repair_all = true },
    200
)
assert(ok and #result.children == 1 and core.current_bp == 1000 and core.components[1].state == 0)
assert(data.materials["4"] == gold)
assert(not Rules.apply(data, c, "gs_salvage", { parent_id = 1, object_id = 2 }, 200))
core.components[1].state = 2
core.components[1].current_bp = 0
assert(Rules.apply(data, c, "gs_salvage", { parent_id = 1, object_id = 2 }, 200))
assert(#core.components == 0 and data.materials["4"] == gold)
local bridge = {
    user_raft_id = 10,
    raft_id = 5,
    pos_x = 1,
    pos_y = 0,
    state = 2,
    current_bp = 0,
    components = {},
}
local far = {
    user_raft_id = 11,
    raft_id = 5,
    pos_x = 2,
    pos_y = 0,
    state = 0,
    current_bp = 1000,
    components = {},
}
table.insert(data.rafts, bridge)
table.insert(data.rafts, far)
assert(not Rules.apply(data, c, "gs_salvage", { parent_id = 0, object_id = 10 }, 200))
assert(Rules.apply(data, c, "gs_build_remove", { parent_id = 0, object_id = 11 }, 200))
assert(Rules.apply(data, c, "gs_salvage", { parent_id = 0, object_id = 10 }, 200))
print("Repair all, salvage and fleet connectivity tests passed")

-- Discovery is zone-scoped and repeated visits never duplicate progress.
c.discoveries[1] = { id = 1, zoneLocation = 1, name = "Barnacle Bill" }
c.discoveries[2] = { id = 2, zoneLocation = 2 }
assert(not Rules.apply(data, c, "discovery_goto", { discoveryid = 2 }, 200))
assert(Rules.apply(data, c, "discovery_goto", { discoveryid = 1 }, 200))
assert(Rules.apply(data, c, "discovery_goto", { discoveryid = 1 }, 200))
assert(#data.discoveries == 1 and data.discoveries[1] == 1)
print("Zone-scoped and idempotent discovery progress passed")

-- Quest completion cannot overflow the signed native material balance.
data.quest_index = 0
data.quest_unread = true
data.materials["2"] = 2147483645
c.quests[1] = { id = 100, event = "read", rewards = { ["2"] = 5 } }
assert(Rules.apply(data, c, "gs_quest_read", { quest_id = 100 }, 200))
assert(data.materials["2"] == 2147483647 and data.quest_index == 1)
print("Quest rewards preserve capped native balance")

-- Water textures are never a valid building surface.
c.footprints[1].asset = "gfx/rafts/raft_core_water.png"
data.blueprints = { 1 }
data.materials["2"], data.materials["3"], data.materials["4"] = 99999, 99999, 99999
assert(
    not Rules.apply(
        data,
        c,
        "gs_build_add",
        { parent_id = 1, object_id = 4, pos_x = 1, pos_y = 1 },
        300
    )
)
assert(Rules.apply(data, c, "gs_settings", { music = 42, sfx = 15 }, 300))
assert(data.settings.music == 42 and data.settings.sfx == 15)
assert(not Rules.apply(data, c, "gs_settings", { music = 101, sfx = 15 }, 300))
assert(not Rules.apply(data, c, "daring_advance", {}, 300))
print("Water placement, settings and safe water daring rules passed")

-- Daring only accrues while eligible and pays a level reward once.
data.daring_level = 0
data.daring_remaining = 60
data.daring_paused = true
data.world.safe = false
Rules.updateDaring(data, c, 400)
assert(data.daring_finish == 460 and not data.daring_paused)
data.world.safe = true
Rules.updateDaring(data, c, 420)
assert(data.daring_remaining == 40 and data.daring_paused)
Rules.updateDaring(data, c, 500)
assert(data.daring_remaining == 40)
data.world.safe = false
Rules.updateDaring(data, c, 500)
assert(data.daring_finish == 540)
assert(not Rules.apply(data, c, "daring_advance", {}, 539))
local beforeGold = data.materials["4"]
local advanced, reward = Rules.apply(data, c, "daring_advance", {}, 540)
assert(advanced and reward.gold == 30 and data.materials["4"] == beforeGold + 30)
assert(not Rules.apply(data, c, "daring_advance", {}, 540))
print("Daring pauses in safe water and rewards are idempotent")

-- Non-tutorial quests progress concurrently and rewards are one-shot.
data.quest_index = 10
data.quest_completed = {}
data.quest_progress = {}
c.quests = {
    {
        id = 1101,
        quest_type_id = 2,
        event = "move_component",
        target = 2,
        rewards = { ["4"] = 20 },
    },
    { id = 1102, quest_type_id = 2, event = "move_component", target = 1, rewards = { ["4"] = 5 } },
}
local oldGold = data.materials["4"]
Rules.advanceQuest(data, c, "move_component")
assert(data.quest_progress["1102"] == 1 and not data.quest_completed["1102"])
assert(data.materials["4"] == oldGold)
assert(Rules.apply(data, c, "gs_quest_claim", { quest_id = 1102 }, 100))
Rules.advanceQuest(data, c, "move_component")
Rules.advanceQuest(data, c, "move_component")
assert(
    data.quest_progress["1101"] == 2
        and not data.quest_completed["1101"]
        and data.materials["4"] == oldGold + 5
)
assert(Rules.apply(data, c, "gs_quest_claim", { quest_id = 1101 }, 100))
assert(not Rules.apply(data, c, "gs_quest_claim", { quest_id = 1101 }, 100))
assert(data.quest_completed["1101"] and data.materials["4"] == oldGold + 25)
print("Concurrent quests and one-shot rewards passed")

-- Purchase only the blueprint's actual missing materials with gold.
local shopping = { materials = { ["2"] = 3, ["4"] = 100 }, blueprints = { 1 } }
local shop = {
    blueprints = {
        [1] = {
            depricated = 0,
            material_1 = 2,
            material_1_amount = 10,
            material_2 = 4,
            material_2_amount = 15,
        },
    },
    materials = { [2] = { gold_cost = 2 } },
}
local accepted, result =
    Rules.apply(shopping, shop, "gs_buy_build_materials", { blueprint_id = 1 }, 100)
assert(
    accepted
        and result.gold_cost == 14
        and shopping.materials["2"] == 10
        and shopping.materials["4"] == 86
)
assert(not Rules.apply(shopping, shop, "gs_buy_build_materials", { blueprint_id = 1 }, 100))
print("Missing blueprint material purchase passed")

-- Use the real object definitions, not the old cross-shaped test fixture.
local actual = Rules.catalogue({
    grid_objects = require("../src/StaticData/grid_objects"),
    blueprints = {
        { blueprint_id = 1, object_id = 4, depricated = 0 },
        { blueprint_id = 2, object_id = 6, depricated = 0 },
    },
    store_items = {},
    zones = {},
    materials = {},
    discoveries = {},
    quests = {},
    map_collision = {},
})
local ringData = {
    rafts = { { user_raft_id = 1, raft_id = 5, state = 0, current_bp = 1000, components = {} } },
    blueprints = { 1, 2 },
    materials = {},
    next_object_id = 1000,
    quest_index = 0,
}
assert(
    Rules.apply(
        ringData,
        actual,
        "gs_build_add",
        { parent_id = 1, object_id = 4, pos_x = 1, pos_y = 1 },
        100
    )
)
assert(
    not Rules.apply(
        ringData,
        actual,
        "gs_build_add",
        { parent_id = 1, object_id = 6, pos_x = 1, pos_y = 1 },
        100
    )
)
assert(
    Rules.apply(
        ringData,
        actual,
        "gs_build_add",
        { parent_id = 1, object_id = 6, pos_x = 2, pos_y = 2 },
        100
    )
)
assert(
    not Rules.apply(
        ringData,
        actual,
        "gs_build_add",
        { parent_id = 1, object_id = 6, pos_x = 2, pos_y = 2 },
        100
    )
)
print("Server ring collision and buildable center passed")

assert(Rules.apply(data, c, "set_fleet_battle", { enabled = true }, 100))
assert(data.world.fleet_battle == true)
assert(not Rules.apply(data, c, "set_fleet_battle", { enabled = 1 }, 100))
assert(Rules.apply(data, c, "set_fleet_battle", { enabled = false }, 100))
assert(data.world.fleet_battle == false)
print("Battle mode opt-in validation passed")

local fillData = {
    rafts = {
        { user_raft_id = 1, raft_id = 5, state = 0, current_bp = 1000, components = {} },
        { user_raft_id = 2, raft_id = 41, state = 0, current_bp = 1000, components = {} },
    },
    next_object_id = 1000,
}
local fillCatalogue = Rules.catalogue({
    grid_objects = require("../src/StaticData/grid_objects"),
    blueprints = {},
    store_items = {},
    zones = {},
    materials = {},
    discoveries = {},
    quests = {},
    map_collision = {},
})
local ok, fill =
    Rules.apply(fillData, fillCatalogue, "admin_cheat", { type = "fill_fighters" }, 100)
assert(
    ok
        and fill.added < 36
        and fill.added > 0
        and #fillData.rafts[1].components == fill.added
        and #fillData.rafts[2].components == 0
)
local cells, largeCount = {}, 0
for _, part in fillData.rafts[1].components do
    local shape = fillCatalogue.footprints[part.component_id].cells
    if #shape > 1 then
        largeCount += 1
    end
    for _, p in shape do
        local x = part.pos_x + (part.flipped == 1 and p[2] or p[1])
        local y = part.pos_y + (part.flipped == 1 and p[1] or p[2])
        local key = x .. ":" .. y
        assert(x >= 0 and x <= 5 and y >= 0 and y <= 5 and not cells[key])
        cells[key] = true
    end
end
local occupied = 0
for _ in cells do
    occupied += 1
end
assert(occupied == 36 and largeCount > 0)
local ok2, fill2 =
    Rules.apply(fillData, fillCatalogue, "admin_cheat", { type = "fill_fighters" }, 100)
assert(ok2 and fill2.added == 0)
print("Admin fighter fill and overlap checks passed")

local BossFleet = require("../src/Server/BossFleet")
local Bosses = require("../src/StaticData/Bosses")
local BattleRules = require("../src/Server/BattleRules")
for _, boss in Bosses do
    for _, whole in { false, true } do
        local rafts = BossFleet.build(fillCatalogue, boss, whole)
        assert(#rafts == boss.Rafts + (whole and 1 or 0))
        local ids = {}
        for _, raft in rafts do
            assert(raft.current_bp > 0 and BattleRules.combatRaft(raft))
            local copy = table.clone(raft)
            copy.components = {}
            for _, part in raft.components do
                assert(not ids[part.user_raft_component_id])
                ids[part.user_raft_component_id] = true
                assert(
                    Rules.canPlace(
                        fillCatalogue,
                        copy,
                        part.component_id,
                        part.pos_x,
                        part.pos_y,
                        part.flipped == 1
                    )
                )
                table.insert(copy.components, part)
            end
        end
    end
end
print("All ten zone boss layouts validated for collisions and functional fighters")

local codeData = { materials = {} }
local codeOK, codeReward = Rules.apply(codeData, c, "redeem_code", { code = " welcome " }, 100)
assert(codeOK and codeReward.materials["2"] == 100 and codeData.materials["2"] == 100)
assert(not Rules.apply(codeData, c, "redeem_code", { code = "WELCOME" }, 100))
assert(not Rules.apply(codeData, c, "redeem_code", { code = "nope" }, 100))
print("Code grants and duplicate protection passed")

local vipData = { materials = {}, perks = { vip = true } }
assert(Rules.applyVIPDaily(vipData, 86400) and vipData.materials["12"] == 3)
assert(not Rules.applyVIPDaily(vipData, 86401))
assert(Rules.applyVIPDaily(vipData, 172800) and vipData.materials["12"] == 6)
data.perks = { vip = true, double_dive = true }
data.materials["2"] = 0
data.materials["3"] = 0
data.materials["4"] = 0
data.rafts[1].state = 0
data.rafts[1].components = {
    {
        user_raft_component_id = 2,
        component_id = 3,
        pos_x = 0,
        pos_y = 0,
        current_bp = 1000,
        state = 0,
        flipped = 0,
    },
}
data.active_dives = {}
local okDive, start = Rules.apply(data, c, "dive_start", { parent_id = 1, object_id = 2 }, 200000)
assert(okDive and start.duration == 40 and start.finish_at == 200040)
assert(not Rules.apply(data, c, "dive_collect", { parent_id = 1, object_id = 2 }, 200039))
local trace2, gears2 = playDive(start.seed, start.duration)
assert(gears2 > 0)
local seed = data.dive_sessions["2"].lootSeed
local expected = DivingGame.rewards(gears2, seed, 2, true)
local okCollect, reward =
    Rules.apply(data, c, "dive_collect", { parent_id = 1, object_id = 2, trace = trace2 }, 200040)
assert(okCollect and reward.gears == gears2)
for id, amount in expected do
    assert(reward.materials[id] == amount)
end
assert(
    not Rules.apply(
        data,
        c,
        "dive_collect",
        { parent_id = 1, object_id = 2, trace = trace2 },
        200040
    )
)
local all = DivingGame.rewards(5000, 17, 1, false)
for id = 1, 12 do
    assert(all[tostring(id)] and all[tostring(id)] > 0)
end
local doubled = DivingGame.rewards(50, 91, 2, false)
local regular = DivingGame.rewards(50, 91, 1, false)
for id, amount in regular do
    assert(doubled[id] == amount * 2)
end
assert(next(DivingGame.rewards(0, 1, 1, false)) == nil)
assert(DivingGame.replay(1, 20, string.rep("!", 601)) == nil)
print("VIP and double dive perks passed")
