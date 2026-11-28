-- Receipt and all currency changes are staged in the same profile mutation.
local ProductGrant = {}

local function integer(n)
    return type(n) == "number" and n > 0 and n <= 2147483647 and n % 1 == 0
end

function ProductGrant.apply(data, purchaseId, product, catalogue)
    if type(purchaseId) ~= "string" or purchaseId == "" then
        return false, false
    end
    data.product_receipts = data.product_receipts or {}
    if data.product_receipts[purchaseId] then
        return true, false
    end
    if product.RepairAll then
        if not catalogue then
            return false, false
        end
        for _, raft in data.rafts do
            local def = catalogue.objects[raft.raft_id]
            if def and raft.state ~= 1 then
                raft.current_bp = def.battle_points
                raft.state = 0
            end
            for _, part in raft.components do
                local d = catalogue.objects[part.component_id]
                if d and part.state ~= 1 then
                    part.current_bp = d.battle_points
                    part.state = 0
                end
            end
        end
        data.product_receipts[purchaseId] = true
        data.revision = (data.revision or 0) + 1
        return true, true
    end
    local grants = product.Grants or { ["11"] = product.Amount }
    if type(grants) ~= "table" or next(grants) == nil then
        return false, false
    end
    for id, amount in grants do
        local numeric = tonumber(id)
        if
            type(id) ~= "string"
            or not integer(numeric)
            or numeric > 12
            or tostring(numeric) ~= id
            or not integer(amount)
        then
            return false, false
        end
        if (data.materials[id] or 0) > 2147483647 - amount then
            return false, false
        end
    end
    for id, amount in grants do
        data.materials[id] = (data.materials[id] or 0) + amount
    end
    data.product_receipts[purchaseId] = true
    data.revision = (data.revision or 0) + 1
    return true, true
end
return ProductGrant
