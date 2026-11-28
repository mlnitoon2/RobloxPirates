-- SmartFox battle response fields shared with the native client.
local Decoder = {}

local function integer(o, key)
    return o:getInt(key) or o:getShort(key) or o:getByte(key)
end

local function raft(o)
    return {
        user_raft_id = integer(o, "user_raft_id"),
        current_bp = integer(o, "current_bp"),
        state = integer(o, "state"),
    }
end

local function part(o)
    return {
        user_raft = integer(o, "user_raft"),
        user_raft_component_id = integer(o, "user_raft_component_id"),
        current_bp = integer(o, "current_bp"),
        state = integer(o, "state"),
    }
end

function Decoder.decode(o)
    local p = {}
    for _, key in
        {
            "sync_counter",
            "attack_x",
            "attack_y",
            "attack_raft",
            "defend_raft",
            "opponent_time",
            "gold_reward",
        }
    do
        p[key] = integer(o, key)
    end
    for _, key in
        {
            "attacker",
            "attack_position_okay",
            "is_boss",
            "winner",
            "draw",
            "retaliation_offer",
            "can_retaliate",
            "retaliation_confirmed",
            "allowAutoAttack_",
            "allow_auto_attack",
        }
    do
        local value = o:getBool(key)
        if value == nil then
            local n = integer(o, key)
            if n ~= nil then
                value = n ~= 0
            end
        end
        p[key] = value
    end
    p.message = o:getUtfString("message")
    p.opponent_name = o:getUtfString("opponent_name")
    local materials = o:getSFSArray("plunder_materials")
    if materials then
        p.plunder_materials = {}
        for i = 1, materials:size() do
            local row = materials:getSFSObject(i)
            if row then
                local id, amount = integer(row, "material"), integer(row, "amount")
                if id and amount then
                    p.plunder_materials[tostring(id)] = amount
                end
            end
        end
    end
    local rows = o:getSFSArray("results")
    if rows then
        p.results = {}
        for i = 1, rows:size() do
            local row = rows:getSFSObject(i)
            if not row then
                continue
            end
            local result = {}
            for _, key in
                { "attack_roll", "defense_roll", "attack_component_id", "defend_component_id" }
            do
                result[key] = integer(row, key)
            end
            for _, key in { "target_raft", "other_target_raft" } do
                local target = row:getSFSObject(key)
                if target then
                    result[key] = raft(target)
                end
            end
            local component = row:getSFSObject("target_component")
            if component then
                result.target_component = part(component)
            end
            local components = row:getSFSArray("target_components")
            if components then
                result.target_components = {}
                for j = 1, components:size() do
                    local entry = components:getSFSObject(j)
                    if entry then
                        table.insert(result.target_components, part(entry))
                    end
                end
            end
            table.insert(p.results, result)
        end
    end
    return p
end
return Decoder
