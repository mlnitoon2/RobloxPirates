local StoreDB = require("../src/Pirates/StoreDB")
local Session = require("../src/Pirates/ClientSession")
local store = StoreDB.new()
store:load({
    store_currency_data = { { storecur_id = 1, currency_name = "gears" } },
    store_item_data = {
        {
            storeitem_id = 1,
            item_name = "wood",
            currency_id = 1,
            price = 2,
            amount = 1,
            object_id = 1,
        },
    },
})
local session = Session.new({ { name = "Wood", bp = 5 } }, store)
assert(not session:purchase(1))
session:awardDive(5)
assert(session:purchase(1))
assert(session.balances[1] == 3 and session.inventory[1] == 4)
assert(store:getStoreInfo("wood").price == 2)
local raft = { components = {} }
function raft:AddObject(id, def, pos)
    self.components[id] = { definition = def, bp = def.bp, position = pos }
    return true
end
function raft:RemoveObject(id)
    self.components[id] = nil
    return true
end
assert(session:place(raft, 1, 0))
assert(session.inventory[1] == 3)
assert(session:remove(raft, 2))
assert(session.inventory[1] == 4)
print("Offline store and inventory checks passed")
