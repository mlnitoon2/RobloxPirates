local SparseGrid = {}
SparseGrid.__index = SparseGrid

function SparseGrid.new()
    return setmetatable({ occupied = {}, entries = {} }, SparseGrid)
end

local function key(p)
    return tostring(p.X) .. ":" .. tostring(p.Y)
end

function SparseGrid:getObjectAt(p)
    return self.occupied[key(p)] or 0
end

function SparseGrid:hasObject(id)
    return self.entries[id] ~= nil
end

function SparseGrid:CanAddObject(footprint, origin, ignore)
    if #footprint == 0 then
        return false
    end
    for _, p in ipairs(footprint) do
        local id = self:getObjectAt(p + origin)
        if id ~= 0 and id ~= ignore then
            return false
        end
    end
    return true
end

function SparseGrid:addObject(id, footprint, origin)
    if id <= 0 or self:hasObject(id) or not self:CanAddObject(footprint, origin) then
        return false
    end
    self.entries[id] = { footprint = table.clone(footprint), origin = origin }
    for _, p in ipairs(footprint) do
        self.occupied[key(p + origin)] = id
    end
    return true
end

function SparseGrid:removeObject(id)
    local e = self.entries[id]
    if not e then
        return false
    end
    for _, p in ipairs(e.footprint) do
        self.occupied[key(p + e.origin)] = nil
    end
    self.entries[id] = nil
    return true
end

function SparseGrid:moveObject(id, origin)
    local e = self.entries[id]
    if not e or not self:CanAddObject(e.footprint, origin, id) then
        return false
    end
    self:removeObject(id)
    return self:addObject(id, e.footprint, origin)
end
return SparseGrid
