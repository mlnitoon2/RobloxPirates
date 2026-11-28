local Decoder = require("../src/Pirates/BattlePacket")
local function object(values)
    local o = {}
    function o:getInt(key)
        return type(values[key]) == "number" and values[key] or nil
    end
    function o:getShort(key)
        return nil
    end
    function o:getByte(key)
        return nil
    end
    function o:getBool(key)
        if type(values[key]) == "boolean" then
            return values[key]
        end
    end
    function o:getUtfString(key)
        return type(values[key]) == "string" and values[key] or nil
    end
    function o:getSFSObject(key)
        return values[key] and object(values[key])
    end
    function o:getSFSArray(key)
        local arr = values[key]
        if not arr then
            return nil
        end
        return {
            size = function()
                return #arr
            end,
            getSFSObject = function(_, i)
                return object(arr[i])
            end,
        }
    end
    return o
end
local p = Decoder.decode(object({
    sync_counter = 2,
    winner = false,
    retaliation_offer = 1,
    can_retaliate = 0,
    allowAutoAttack_ = false,
    gold_reward = 25,
    opponent_name = "Pirate",
    results = {
        {
            attack_roll = 6,
            defense_roll = 1,
            attack_component_id = 7,
            target_raft = { user_raft_id = 2, current_bp = 10, state = 0 },
            other_target_raft = { user_raft_id = 1, current_bp = 50, state = 0 },
            target_components = {
                { user_raft = 2, user_raft_component_id = 3, current_bp = 0, state = 2 },
            },
        },
    },
    plunder_materials = { { material = 2, amount = 5 } },
}))
assert(
    p.sync_counter == 2 and p.winner == false and p.retaliation_offer and p.can_retaliate == false
)
assert(p.allowAutoAttack_ == false and p.gold_reward == 25 and p.opponent_name == "Pirate")
assert(p.results[1].other_target_raft.user_raft_id == 1 and p.results[1].attack_component_id == 7)
assert(p.results[1].target_components[1].current_bp == 0 and p.plunder_materials["2"] == 5)
local Player = require("../src/Pirates/Player")
local player = Player.new()
player.rafts[2] = { id = 2, bp = 50, components = { [3] = { id = 3, bp = 20 } } }
local damage = player:HandleBattleOutcome(p.results)
assert(#damage == 2 and damage[1].amount == 40 and damage[2].amount == 20)
assert(#player:HandleBattleOutcome(p.results) == 0)
print("Battle packet decoding and damage deltas passed")
