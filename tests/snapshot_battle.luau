local BattleRules = require("../src/Server/BattleRules")
local own = {
    display_name = "Own",
    rafts = { { user_raft_id = 1, current_bp = 100, state = 0, components = {} } },
}
local enemy = {
    display_name = "Enemy",
    rafts = { { user_raft_id = 1, current_bp = 50, state = 0, components = {} } },
}
local battle = BattleRules.new(own, enemy, true)
local function roll()
    return 6
end
assert(
    not BattleRules.apply(
        battle,
        "gs_battle_select_raft",
        { sync_counter = 0, attack_raft = 1, defend_raft = 1000001 },
        roll
    )
)
assert(
    BattleRules.apply(
        battle,
        "gs_battle_position",
        { sync_counter = 0, attack_x = 0, attack_y = 0 },
        roll
    )
)
assert(
    BattleRules.apply(
        battle,
        "gs_battle_select_raft",
        { sync_counter = 1, attack_raft = 1, defend_raft = 1000001 },
        roll
    )
)
assert(
    not BattleRules.apply(battle, "gs_battle_attack", { sync_counter = 2, attack_dice = 2 }, roll)
)
assert(BattleRules.apply(battle, "gs_battle_client_ready", { sync_counter = 2 }, roll))
local index = 0
local function fixedRoll()
    index += 1
    return index % 2 == 1 and 6 or 1
end
local accepted, packets =
    BattleRules.apply(battle, "gs_battle_attack", { sync_counter = 2, attack_dice = 1 }, fixedRoll)
assert(accepted and packets[2].command == "gs_battle_over" and battle.won)
assert(enemy.rafts[1].current_bp == 50)
assert(
    not BattleRules.apply(
        battle,
        "gs_battle_attack",
        { sync_counter = 2, attack_dice = 1 },
        fixedRoll
    )
)
local ok, _, finish = BattleRules.apply(battle, "gs_battle_plunder", {}, roll)
assert(ok and finish == "plunder")
print("Snapshot battle rules passed")

local isolated = {
    rafts = {
        {
            user_raft_id = 1,
            current_bp = 100,
            state = 0,
            components = { { user_raft_component_id = 3, current_bp = 20, state = 0 } },
        },
    },
}
local copy = BattleRules.new(isolated, isolated, true)
copy.ownRafts[1].components[1].current_bp = 0
assert(isolated.rafts[1].components[1].current_bp == 20)
assert(copy.opponentRafts[1].components[1].current_bp == 20)
print("Independent snapshot component tables passed")

-- Fair snapshot battles allow both sides to take damage.
local fight = BattleRules.new(own, enemy, true)
fight.fairFight = true
assert(
    not BattleRules.apply(
        fight,
        "gs_battle_position",
        { sync_counter = 0, attack_x = 0, attack_y = 0 },
        roll
    )
)
assert(
    BattleRules.apply(
        fight,
        "gs_battle_position",
        { sync_counter = 0, attack_x = 1, attack_y = 0 },
        roll
    )
)
assert(
    BattleRules.apply(
        fight,
        "gs_battle_select_raft",
        { sync_counter = 1, attack_raft = 1, defend_raft = 1000001 },
        roll
    )
)
assert(BattleRules.apply(fight, "gs_battle_client_ready", { sync_counter = 2 }, roll))
local count = 0
local ok, packets = BattleRules.apply(
    fight,
    "gs_battle_attack",
    { sync_counter = 2, attack_dice = 1 },
    function()
        count += 1
        return count % 2 == 1 and 1 or 6
    end
)
assert(ok and fight.ownRafts[1].current_bp == 50 and fight.opponentRafts[1].current_bp == 50)
assert(packets[1].data.results[1].other_target_raft.current_bp == 50)
print("Fair snapshot counter-damage passed")

local armored = BattleRules.new(own, {
    rafts = {
        {
            user_raft_id = 1,
            current_bp = 50,
            state = 0,
            components = { { user_raft_component_id = 3, current_bp = 30, state = 0 } },
        },
    },
}, true)
armored.fairFight = true
assert(
    BattleRules.apply(
        armored,
        "gs_battle_position",
        { sync_counter = 0, attack_x = 1, attack_y = 0 },
        roll
    )
)
assert(
    BattleRules.apply(
        armored,
        "gs_battle_select_raft",
        { sync_counter = 1, attack_raft = 1, defend_raft = 1000001 },
        roll
    )
)
assert(BattleRules.apply(armored, "gs_battle_client_ready", { sync_counter = 2 }, roll))
local n = 0
local ok, packets = BattleRules.apply(
    armored,
    "gs_battle_attack",
    { sync_counter = 2, attack_dice = 1 },
    function()
        n += 1
        return n % 2 == 1 and 6 or 1
    end
)
assert(
    ok
        and armored.opponentRafts[1].current_bp == 30
        and armored.opponentRafts[1].components[1].state == 2
)
assert(packets[1].data.results[1].target_components[1].current_bp == 0)
print("Fair snapshot component damage passed")

local Combat = require("../src/Server/BattleCombat")
local function armedProfile(tier, hp)
    return {
        bot_tier = tier,
        rafts = {
            {
                user_raft_id = 1,
                raft_id = 5,
                pos_x = 0,
                pos_y = 0,
                state = 0,
                current_bp = 1000,
                components = {
                    { user_raft_component_id = 7, component_id = 6, state = 0, current_bp = hp },
                },
            },
        },
    }
end
local function botPool(count)
    local b = BattleRules.new(
        armedProfile(2, 1000),
        armedProfile(1, 100),
        true,
        { BATTLE_DAMAGE_PER_PIP = 30 }
    )
    b.bot = true
    b.fairFight = true
    local function fixed()
        return 3
    end
    assert(
        BattleRules.apply(
            b,
            "gs_battle_position",
            { sync_counter = 0, attack_x = 1, attack_y = 0 },
            fixed
        )
    )
    assert(BattleRules.apply(b, "gs_battle_select_raft", { sync_counter = 1, own_raft = 1 }, fixed))
    assert(BattleRules.apply(b, "gs_battle_client_ready", { sync_counter = 2 }, fixed))
    local ok, packets =
        BattleRules.apply(b, "gs_battle_attack", { sync_counter = 2, attack_dice = count }, fixed)
    assert(ok)
    return packets[1].data.results[1].defend_count
end
assert(botPool(1) == botPool(8) and botPool(1) > 1)
local weak, strong = armedProfile(1, 100), armedProfile(4, 1000)
assert(Combat.botDice(weak.rafts, strong.rafts, 8, 1, function()
    return 3
end) < Combat.botDice(strong.rafts, weak.rafts, 8, 4, function()
    return 3
end))
print("Independent bot decision and difficulty checks passed")

local retreatBattle = BattleRules.new(
    armedProfile(2, 1000),
    armedProfile(1, 100),
    true,
    { BATTLE_DAMAGE_PER_PIP = 30 }
)
retreatBattle.sync = 8
local retreatOK, retreatPackets, completion = BattleRules.apply(
    retreatBattle,
    "gs_battle_retreat",
    { sync_counter = 1 },
    function()
        return 3
    end
)
assert(retreatOK and completion == "end" and retreatPackets[1].command == "gs_battle_retreat")
local nextBattle = BattleRules.new(
    armedProfile(2, 1000),
    armedProfile(1, 100),
    true,
    { BATTLE_DAMAGE_PER_PIP = 30 }
)
assert(nextBattle.sync == 0)
print("Retreat accepts stale dice sync; fresh battle starts clean")

local morale = BattleRules.new(armedProfile(2, 5000), armedProfile(1, 4000), true, {})
morale.bot = true
morale.roundsFought = 2
assert(BattleRules.forfeitChance(morale) == 0)
morale.opponentRafts[1].current_bp = 300
morale.opponentRafts[1].components[1].current_bp = 900
assert(BattleRules.forfeitChance(morale) == 2)
morale.opponentRafts[1].components[1].current_bp = 200
assert(BattleRules.forfeitChance(morale) == 4)
for _, flag in { "boss", "snapshot", "debug" } do
    morale[flag] = true
    assert(BattleRules.forfeitChance(morale) == 0)
    morale[flag] = false
end
morale.roundsFought = 1
assert(BattleRules.forfeitChance(morale) == 0)
print("Low-BP surrender chance and boss exclusion passed")

local Raid = require("../src/Server/OfflineRaidRules")
local now = 700000
local rows = {}
for i = 1, 50 do
    rows[-i] = {
        user_id = -i,
        owner_id = i,
        zone = 1,
        offline_at = now - 100,
        safe = 0,
        available = true,
        battle_points = 100,
        rafts = {},
        fleet_battle = false,
    }
end
rows[-51] = {
    user_id = -51,
    owner_id = 51,
    offline_at = now - Raid.WEEK,
    safe = 0,
    available = true,
    battle_points = 100,
    rafts = {},
}
local sample = Raid.sample(rows, "server-a", 1, false, now, 8)
local again = Raid.sample(rows, "server-a", 1, false, now, 8)
local other = Raid.sample(rows, "server-b", 1, false, now, 8)
local count, different = 0, false
for id in sample do
    count += 1
    assert(again[id])
    if not other[id] then
        different = true
    end
end
assert(count == 8 and different and not sample[-51])
assert(not Raid.eligible(rows[-51], now))
local record = { seq = 0, pending = {}, row = { rafts = armedProfile(2, 1000).rafts } }
Raid.recordDamage(record, { { id = 1, bp = 800, components = { { id = 7, bp = 400 } } } })
assert(record.seq == 1 and record.row.rafts[1].components[1].current_bp == 400)
local defender = armedProfile(2, 1000)
assert(
    Raid.apply(defender, record)
        and defender.rafts[1].current_bp == 800
        and defender.rafts[1].components[1].current_bp == 400
)
defender.rafts[1].current_bp = 1000
assert(not Raid.apply(defender, record) and defender.rafts[1].current_bp == 1000)
Raid.recordDamage(record, { { id = 1, bp = 800, components = { { id = 7, bp = 0 } } } })
assert(
    Raid.apply(defender, record)
        and defender.rafts[1].current_bp == 1000
        and defender.rafts[1].components[1].state == 2
)
assert(record.seq == 2)
print("Offline raid expiry, stable server sampling and durable damage receipts passed")
