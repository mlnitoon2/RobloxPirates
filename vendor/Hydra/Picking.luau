local Picking = {}

-- Inverse affine transform for a point in a trimmed sprite rectangle.

function Picking.localPoint(matrix, x, y)
    local a, b, c, d, tx, ty = table.unpack(matrix)
    local determinant = a * d - b * c
    if math.abs(determinant) < 1e-9 then
        return nil
    end
    x -= tx
    y -= ty
    return (d * x - c * y) / determinant, (a * y - b * x) / determinant
end

function Picking.contains(matrix, x, y, left, top, width, height)
    local u, v = Picking.localPoint(matrix, x, y)
    return u ~= nil and u >= left and v >= top and u < left + width and v < top + height
end

function Picking.intersect(a, b)
    local x, y = math.max(a[1], b[1]), math.max(a[2], b[2])
    local right, bottom = math.min(a[3], b[3]), math.min(a[4], b[4])
    if right <= x or bottom <= y then
        return nil
    end
    return { x, y, right, bottom }
end

return Picking
