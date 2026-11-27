-- Local representation of the original store_item_data / store_currency_data / store_group_data.
local StoreDB = {}
StoreDB.__index = StoreDB

function StoreDB.new()
    return setmetatable({ items = {}, currencies = {}, groups = {} }, StoreDB)
end

function StoreDB:initializeStore()
    table.clear(self.items)
    table.clear(self.currencies)
    table.clear(self.groups)
end

function StoreDB:load(packet)
    local items, currencies, groups = {}, {}, {}
    for _, row in ipairs(packet.store_currency_data or {}) do
        assert(
            type(row.storecur_id) == "number"
                and row.storecur_id > 0
                and not currencies[row.storecur_id],
            "Invalid currency"
        )
        currencies[row.storecur_id] = table.clone(row)
    end
    for _, row in ipairs(packet.store_group_data or {}) do
        assert(
            type(row.storegroup_id) == "number"
                and row.storegroup_id > 0
                and not groups[row.storegroup_id],
            "Invalid group"
        )
        groups[row.storegroup_id] = table.clone(row)
    end
    for _, row in ipairs(packet.store_item_data or {}) do
        assert(
            type(row.storeitem_id) == "number"
                and row.storeitem_id > 0
                and not items[row.storeitem_id],
            "Invalid item"
        )
        assert(
            type(row.price) == "number"
                and row.price >= 0
                and type(row.amount) == "number"
                and row.amount > 0,
            "Invalid item quantity"
        )
        items[row.storeitem_id] = table.clone(row)
    end
    self.items, self.currencies, self.groups = items, currencies, groups
end

function StoreDB:getStoreInfo(key)
    if type(key) == "number" then
        return self.items[key]
    end
    for _, row in pairs(self.items) do
        if row.item_name == key then
            return row
        end
    end
end
return StoreDB
