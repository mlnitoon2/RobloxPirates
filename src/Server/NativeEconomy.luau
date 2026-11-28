local NativeEconomy = {}

-- Native BlueprintInfo traverses slots 4, 3, 2, 1. Rates are indexed
-- by the eligible slot traversal count, not the material ID.
-- Missing historical rates must not silently become invented prices.

function NativeEconomy.quote(blueprint, tuning, operation, raftMaterialId)
    assert(operation == "repair" or operation == "salvage", "invalid quote operation")
    local prefix = operation == "repair" and "REPAIR_RATE_" or "RECOVER_RATE_"
    local result = {}
    local index = 0
    for slot = 4, 1, -1 do
        local key = "material_" .. slot
        local material = blueprint[key] or 0
        local amount = blueprint[key .. "_amount"] or 0
        if material > 0 and amount > 0 then
            local rateKey = prefix
                .. (material == (raftMaterialId or 9) and "RAFT" or tostring(index))
            local rate = tuning[rateKey]
            if
                type(rate) ~= "number"
                or rate ~= rate
                or rate < 0
                or rate > 100000
                or rate % 1 ~= 0
            then
                return nil, "Missing or invalid " .. rateKey
            end
            local quantity = math.floor(amount * rate / 100)
            if quantity > 0 then
                result[material] = (result[material] or 0) + quantity
            end
            index += 1
        end
    end
    return result
end

return NativeEconomy
