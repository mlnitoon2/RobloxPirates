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

-- Rows are packed into hexadecimal bytes, least significant bit first.
-- A missing mask retains the rectangle-only behavior for unconverted art.

function Picking.alphaAt(mask, x, y)
    if not mask then
        return true
    end
    x, y = math.floor(x), math.floor(y)
    if x < 0 or y < 0 or x >= mask.width or y >= mask.height then
        return false
    end
    local row = mask.rows[y + 1]
    if not row then
        return false
    end
    local index = math.floor(x / 8) * 2 + 1
    local byte = tonumber(row:sub(index, index + 1), 16)
    return byte ~= nil and bit32.band(byte, bit32.lshift(1, x % 8)) ~= 0
end

return Picking
