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
assert(Rules.position(match, 1, 0))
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

-- Destroying one selected raft must not award victory over a surviving fleet.
local multi = {
    rafts = {
        { user_raft_id = 1, current_bp = 50, state = 0, components = {} },
        { user_raft_id = 2, pos_x = 0, pos_y = 1, current_bp = 50, state = 0, components = {} },
    },
}
local fleetMatch = Rules.new(first, multi)
assert(Rules.position(fleetMatch, 1, 0) and Rules.select(fleetMatch, 1, 2))
local function resolve()
    assert(Rules.ready(fleetMatch, 1) and Rules.ready(fleetMatch, 2))
    assert(Rules.submit(fleetMatch, 1, 1, function()
        return 6
    end))
    local rolls = 0
    assert(Rules.submit(fleetMatch, 2, 1, function()
        rolls += 1
        return rolls == 1 and 6 or 1
    end))
end
resolve()
assert(fleetMatch.phase == "select" and fleetMatch.winner == nil)
assert(Rules.damageForSide(fleetMatch, 2)[1].id == 1)
assert(not Rules.select(fleetMatch, 1, 2))
assert(Rules.select(fleetMatch, 1, 3))
resolve()
assert(fleetMatch.phase == "over" and fleetMatch.winner == 1)
assert(Rules.damageForSide(fleetMatch, 2)[1].id == 2)

local reversed = Rules.new(multi, multi)
assert(Rules.position(reversed, 1, 0) and Rules.select(reversed, 1, 3))
assert(Rules.swapStance(reversed))
assert(Rules.ready(reversed, 1, true) and Rules.ready(reversed, 2, true))
assert(Rules.submit(reversed, 1, 1, function()
    return 6
end))
local rollIndex = 0
assert(Rules.submit(reversed, 2, 1, function()
    rollIndex += 1
    return rollIndex == 1 and 6 or 1
end))
assert(reversed.phase == "select")
assert(Rules.select(reversed, 3, 2))
assert(reversed.targets[1].user_raft_id == 2 and reversed.targets[2].user_raft_id == 3)
print("Multi-raft live combat and reversed stance selection passed")

-- Selection is side-owned and cannot start a round until both choices arrive.
local private = Rules.new(first, second)
assert(Rules.position(private, 1, 0))
assert(not Rules.selectOwn(private, 1, 2))
assert(Rules.selectOwn(private, 1, 1))
assert(private.phase == "select")
assert(not Rules.selectOwn(private, 1, 1))
assert(Rules.selectOwn(private, 2, 2))
assert(private.phase == "fight")
local protected = Rules.new(
    { rafts = { { user_raft_id = 1, raft_id = 41, current_bp = 50, state = 0, components = {} } } },
    second
)
assert(Rules.position(protected, 1, 0))
assert(not Rules.selectOwn(protected, 1, 1))
print("Private raft selection and protected core tests passed")

local armed = {
    raft_id = 5,
    user_raft_id = 10,
    state = 0,
    current_bp = 1000,
    components = { { component_id = 6, state = 0, current_bp = 100 } },
}
assert(Rules.combatRaft(armed))
armed.components[1].state = 2
armed.components[1].current_bp = 0
assert(not Rules.combatRaft(armed))
armed.components[1] = { component_id = 3, state = 0, current_bp = 100 }
assert(not Rules.combatRaft(armed))
print("Weapon exhaustion checks passed")

local Combat = require("../src/Server/BattleCombat")
local rows, a, d = Combat.rollPools(3, 1, function()
    return 6
end, function()
    return 2
end)
assert(#rows == 3 and rows[1].attack_count == 3 and rows[1].defend_count == 1)
assert(rows[2].defense_active == false and a == 10 and d == 0)
local function fullProfile()
    return {
        world = { fleet_battle = true },
        rafts = {
            {
                user_raft_id = 1,
                raft_id = 5,
                pos_x = 0,
                pos_y = 0,
                state = 0,
                current_bp = 1000,
                components = {
                    { user_raft_component_id = 10, component_id = 6, state = 0, current_bp = 100 },
                },
            },
            {
                user_raft_id = 2,
                raft_id = 5,
                pos_x = 0,
                pos_y = 1,
                state = 0,
                current_bp = 1000,
                components = {
                    { user_raft_component_id = 11, component_id = 6, state = 0, current_bp = 100 },
                },
            },
            {
                user_raft_id = 3,
                raft_id = 41,
                pos_x = 0,
                pos_y = 2,
                state = 0,
                current_bp = 1000,
                components = {},
            },
        },
    }
end
local broad = Rules.new(fullProfile(), fullProfile(), { BATTLE_DAMAGE_PER_PIP = 30 })
assert(broad.whole and Rules.position(broad, 1, 0))
assert(Rules.selectOwn(broad, 1, 1))
assert(Rules.selectOwn(broad, 2, 4))
assert(Rules.ready(broad, 1) and Rules.ready(broad, 2))
local function high()
    return 6
end
assert(Rules.submit(broad, 1, 1, high))
local tick = 0
local ok, results = Rules.submit(broad, 2, 1, function()
    tick += 1
    return tick % 2 == 1 and 6 or 1
end)
assert(ok and #results[1].target_rafts == 4)
assert(
    broad.fleets[2].rafts[1].components[1].current_bp == 0
        and broad.fleets[2].rafts[2].components[1].current_bp == 0
)
assert(broad.fleets[2].rafts[3].current_bp == 1000 and broad.phase == "over")
assert(#Rules.damageForSide(broad, 2) == 3)
print("Independent dice and whole-fleet combat passed")
