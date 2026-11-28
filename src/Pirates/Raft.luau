local SparseGrid = require(script.Parent.SparseGrid)
local Raft = {}
Raft.__index = Raft

function Raft.new(id, position, points)
    return setmetatable({
        id = id,
        position = position,
        bp = points or 0,
        maxBP = points or 0,
        state = 0,
        components = {},
        grid = SparseGrid.new(),
        bonusBattlePoints = 0,
    }, Raft)
end

function Raft:GridDimensionsX()
    return 6
end

function Raft:GridDimensionsY()
    return 6
end

function Raft:Destroyed()
    return self.state == 2
end

function Raft:CanAddObject(def, pos, ignore)
    if
        self.state ~= 0
        or (self.definition and self.definition.asset == "gfx/rafts/raft_core_water.png")
        or def.type ~= 1
        or #def.cells == 0
    then
        return false
    end
    for _, p in ipairs(def.cells) do
        local c = p + pos
        if c.X < 0 or c.Y < 0 or c.X >= 6 or c.Y >= 6 then
            return false
        end
    end
    -- Existing saves may contain overlapping objects rejected by sparse
    -- grid loading. Validate every saved footprint, not just registered ones.
    for id, component in self.components do
        if id ~= ignore then
            for _, occupied in component.definition.cells do
                for _, candidate in def.cells do
                    if occupied + component.position == candidate + pos then
                        return false
                    end
                end
            end
        end
    end
    return self.grid:CanAddObject(def.cells, pos, ignore)
end

function Raft:AddObject(id, def, pos)
    if not self:CanAddObject(def, pos) or not self.grid:addObject(id, def.cells, pos) then
        return false
    end
    self.components[id] = { id = id, definition = def, position = pos, bp = def.bp or 0, state = 0 }
    return true
end

function Raft:MoveObject(id, pos)
    local c = self.components[id]
    if
        not c
        or not self:CanAddObject(c.definition, pos, id)
        or not self.grid:moveObject(id, pos)
    then
        return false
    end
    c.position = pos
    return true
end

function Raft:RemoveObject(id)
    if not self.grid:removeObject(id) then
        return false
    end
    self.components[id] = nil
    return true
end

function Raft:GetBattlePoints()
    if self:Destroyed() then
        return 0
    end
    local n = self.bp + self.bonusBattlePoints
    for _, c in pairs(self.components) do
        n += c.bp
    end
    return math.clamp(n, 0, 2147483647)
end

function Raft:GetTotalBattlePoints()
    local n = self.maxBP
    for _, c in pairs(self.components) do
        n += c.definition.bp or 0
    end
    return math.clamp(n, 0, 2147483647)
end

function Raft:GetHealth()
    local total = self:GetTotalBattlePoints()
    if total == 0 then
        return 0
    end
    return (self:GetBattlePoints() - self.bonusBattlePoints) / total
end
return Raft
