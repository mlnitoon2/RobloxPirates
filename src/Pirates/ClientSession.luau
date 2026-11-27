local ClientSession = {}
ClientSession.__index = ClientSession
-- Offline preview model; no remote requests, real purchases, or persistent data.
function ClientSession.new(catalogue, store)
    return setmetatable(
        {
            catalogue = catalogue,
            store = store,
            balances = { [1] = 0 },
            inventory = { [1] = 3, [2] = 1, [3] = 1 },
            nextId = 2,
            zone = "map_big_blue",
        },
        ClientSession
    )
end
function ClientSession:awardDive(gears)
    self.balances[1] += math.max(0, math.floor(gears))
end
function ClientSession:purchase(itemId)
    local row = self.store:getStoreInfo(itemId)
    if not row or not self.catalogue[row.object_id] then
        return false, "Unavailable"
    end
    local balance = self.balances[row.currency_id] or 0
    if balance < row.price then
        return false, "Not enough gears"
    end
    self.balances[row.currency_id] = balance - row.price
    self.inventory[row.object_id] = (self.inventory[row.object_id] or 0) + row.amount
    return true, "Purchased"
end
function ClientSession:place(raft, index, pos)
    if (self.inventory[index] or 0) <= 0 then
        return false, "No items in inventory"
    end
    local def = self.catalogue[index]
    if not def or not raft:AddObject(self.nextId, def, pos) then
        return false, "Invalid placement"
    end
    self.nextId += 1
    self.inventory[index] -= 1
    return true
end
function ClientSession:remove(raft, id)
    local part = raft.components[id]
    if not part then
        return false
    end
    if not raft:RemoveObject(id) then
        return false
    end
    local index = table.find(self.catalogue, part.definition)
    if index then
        self.inventory[index] = (self.inventory[index] or 0) + 1
    end
    return true
end
function ClientSession:repair(raft, id)
    local part = raft.components[id]
    if not part then
        return false
    end
    local missing = math.max(0, part.definition.bp - part.bp)
    if missing == 0 then
        return false, "Already repaired"
    end
    if self.balances[1] < missing then
        return false, "Not enough gears"
    end
    self.balances[1] -= missing
    part.bp = part.definition.bp
    part.state = 0
    return true
end
return ClientSession
