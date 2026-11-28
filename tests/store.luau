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

local ProductGrant = require("../src/Server/ProductGrant")
local wallet = { materials = { ["11"] = 0 }, revision = 0 }
local ok, changed = ProductGrant.apply(wallet, "receipt-1", { Amount = 15 })
assert(ok and changed and wallet.materials["11"] == 15)
ok, changed = ProductGrant.apply(wallet, "receipt-1", { Amount = 15 })
assert(ok and not changed and wallet.materials["11"] == 15)
assert(not ProductGrant.apply(wallet, "receipt-2", { Amount = -1 }))
print("Developer product receipt mutation passed")

local multi = { Grants = { ["4"] = 500, ["2"] = 250, ["3"] = 150 } }
assert(ProductGrant.apply(wallet, "multi", multi))
assert(
    wallet.materials["4"] == 500 and wallet.materials["2"] == 250 and wallet.materials["3"] == 150
)
assert(ProductGrant.apply(wallet, "multi", multi))
assert(wallet.materials["4"] == 500)
assert(not ProductGrant.apply(wallet, "invalid", { Grants = { ["2"] = 10, ["99"] = 1 } }))
assert(wallet.materials["2"] == 250 and not wallet.product_receipts.invalid)
assert(not ProductGrant.apply(wallet, "empty", {}))
print("Atomic multi-material grants passed")

local damaged = {
    materials = {},
    rafts = {
        {
            raft_id = 5,
            current_bp = 1,
            state = 2,
            components = {
                { component_id = 6, state = 2, current_bp = 0 },
                { component_id = 7, state = 1, current_bp = 0 },
            },
        },
    },
}
local cat = {
    objects = {
        [5] = { battle_points = 1000 },
        [6] = { battle_points = 200 },
        [7] = {
            battle_points = 300,
        },
    },
}
assert(ProductGrant.apply(damaged, "repair", { RepairAll = true }, cat))
assert(
    damaged.rafts[1].current_bp == 1000
        and damaged.rafts[1].components[1].current_bp == 200
        and damaged.rafts[1].components[2].state == 1
)
damaged.rafts[1].current_bp = 500
assert(ProductGrant.apply(damaged, "repair", { RepairAll = true }, cat))
assert(damaged.rafts[1].current_bp == 500)
print("Repair receipt is idempotent and preserves construction")
