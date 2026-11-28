-- Packet model matching the reconstructed rp::Player. No invented material IDs.
local Player = {}
Player.__index = Player

local function each(object, key, fn)
    local a = object:getSFSArray(key)
    if a then
        for i = 1, a:size() do
            local row = a:getSFSObject(i)
            if row then
                fn(row)
            end
        end
    end
end

local function int(o, k)
    return o:getInt(k) or o:getShort(k) or o:getByte(k) or 0
end

local function part(o, isRaft)
    return {
        id = int(o, isRaft and "user_raft_id" or "user_raft_component_id"),
        type = int(o, isRaft and "raft" or "component"),
        x = int(o, "pos_x"),
        y = int(o, "pos_y"),
        bp = int(o, "current_bp"),
        state = int(o, "state"),
        remaining = int(o, "time_remaining_secs"),
        flipped = int(o, "flipped"),
        components = {},
    }
end

function Player.new()
    return setmetatable(
        { rafts = {}, materials = {}, owned = {}, knownZones = {}, playerName = "", safe = true },
        Player
    )
end

function Player:initWithSFSObject(data)
    local rafts, materials, owned = {}, {}, {}
    each(data, "rafts", function(row)
        local r = part(row, true)
        each(row, "components", function(c)
            local p = part(c, false)
            r.components[p.id] = p
        end)
        if r.id > 0 then
            rafts[r.id] = r
        end
    end)
    each(data, "materials", function(row)
        materials[int(row, "material")] = int(row, "amount")
    end)
    each(data, "blueprints", function(row)
        owned[int(row, "blueprint")] = true
    end)
    self.rafts, self.materials, self.owned = rafts, materials, owned
    self.playerName = data:getUtfString("display_name") or ""
end

function Player:initWithProfile(profile)
    self.playerName = profile.display_name or ""
    self.vip = profile.vip == true or (profile.perks and profile.perks.vip == true) or false
    self.rafts = {}
    for _, raft in profile.rafts do
        local entry = {
            id = raft.user_raft_id,
            type = raft.raft_id,
            x = raft.pos_x,
            y = raft.pos_y,
            bp = raft.current_bp,
            state = raft.state,
            components = {},
        }
        for _, component in raft.components do
            entry.components[component.user_raft_component_id] = {
                id = component.user_raft_component_id,
                type = component.component_id,
                bp = component.current_bp,
                state = component.state,
                x = component.pos_x,
                y = component.pos_y,
                flipped = component.flipped,
                finish_at = component.finish_at,
            }
        end
        self.rafts[entry.id] = entry
    end
end

function Player:GetRaftByID(id)
    return self.rafts[id]
end

function Player:GetRaftAtPosition(x, y)
    for _, r in pairs(self.rafts) do
        if r.x == x and r.y == y then
            return r
        end
    end
end

function Player:GetAvailableEdgeGridSpace()
    local result, seen = {}, {}
    for _, r in pairs(self.rafts) do
        if r.state ~= 2 then
            for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                local x, y = r.x + d[1], r.y + d[2]
                local key = x .. ":" .. y
                if not seen[key] and not self:GetRaftAtPosition(x, y) then
                    seen[key] = true
                    table.insert(result, { x = x, y = y })
                end
            end
        end
    end
    table.sort(result, function(a, b)
        return a.x == b.x and a.y < b.y or a.x < b.x
    end)
    return result
end

function Player:RaftsConnectedToRaft(id)
    if not self.rafts[id] then
        return {}
    end
    local ids, seen = { id }, { [id] = true }
    local index = 1
    while index <= #ids do
        local a = self.rafts[ids[index]]
        index += 1
        for key, b in pairs(self.rafts) do
            if not seen[key] and math.abs(a.x - b.x) + math.abs(a.y - b.y) == 1 then
                seen[key] = true
                table.insert(ids, key)
            end
        end
    end
    return ids
end

function Player:HandleBattleOutcome(results)
    local damage = {}
    for _, row in ipairs(results or {}) do
        for _, target in row.target_rafts or { row.target_raft, row.other_target_raft } do
            local raft = target and self.rafts[target.user_raft_id]
            if raft then
                if target.current_bp ~= nil then
                    local nextBP = math.max(0, target.current_bp)
                    if nextBP < raft.bp then
                        table.insert(
                            damage,
                            { raft = raft.id, amount = raft.bp - nextBP, destroyed = nextBP == 0 }
                        )
                    end
                    raft.bp = nextBP
                end
                if target.state ~= nil then
                    raft.state = target.state
                end
            end
        end
        for _, part in row.target_components or { row.target_component } do
            local parent = part and self.rafts[part.user_raft]
            local component = parent and parent.components[part.user_raft_component_id]
            if component then
                if part.current_bp ~= nil then
                    local nextBP = math.max(0, part.current_bp)
                    if nextBP < component.bp then
                        table.insert(damage, {
                            raft = parent.id,
                            component = component.id,
                            amount = component.bp - nextBP,
                            x = component.x,
                            y = component.y,
                            destroyed = nextBP == 0,
                        })
                    end
                    component.bp = nextBP
                end
                if part.state ~= nil then
                    component.state = part.state
                end
            end
        end
    end
    return damage
end

function Player:currentBP()
    local sum = 0
    for _, r in pairs(self.rafts) do
        if r.state == 2 then
            continue
        end
        sum += r.bp
        for _, p in pairs(r.components) do
            if p.state ~= 2 then
                sum += p.bp
            end
        end
    end
    return math.clamp(sum, 0, 2147483647)
end
return Player
