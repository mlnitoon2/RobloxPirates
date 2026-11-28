-- Pure receipt mutation. The caller saves this entire profile before acknowledging.
local ProductGrant = {}

function ProductGrant.apply(data, purchaseId, product)
    if
        type(purchaseId) ~= "string"
        or purchaseId == ""
        or type(product.Amount) ~= "number"
        or product.Amount <= 0
        or product.Amount % 1 ~= 0
    then
        return false, false
    end
    data.product_receipts = data.product_receipts or {}
    if data.product_receipts[purchaseId] then
        return true, false
    end
    local balance = data.materials["11"] or 0
    if balance + product.Amount > 2147483647 then
        return false, false
    end
    data.materials["11"] = balance + product.Amount
    data.product_receipts[purchaseId] = true
    data.revision = (data.revision or 0) + 1
    return true, true
end
return ProductGrant
