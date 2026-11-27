local NineSlice = {}

function NineSlice.new(parent, resources, cell, border, width, height, z)
    if not cell or cell.w <= 0 or cell.h <= 0 then
        return nil
    end
    local label = Instance.new("ImageLabel")
    label.BackgroundTransparency = 1
    label.Image = resources:image(cell.image)
    label.ImageRectOffset = Vector2.new(cell.x or 0, cell.y or 0)
    label.ImageRectSize = Vector2.new(cell.w, cell.h)
    label.Size = UDim2.fromOffset(width, height)
    label.ZIndex = z or 1
    local left = math.clamp(border.left or 0, 0, cell.w)
    local top = math.clamp(border.top or 0, 0, cell.h)
    local right = math.clamp(cell.w - (border.right or 0), left, cell.w)
    local bottom = math.clamp(cell.h - (border.bottom or 0), top, cell.h)
    if cell.x == 0 and cell.y == 0 and right > left and bottom > top then
        label.ScaleType = Enum.ScaleType.Slice
        label.SliceCenter = Rect.new(left, top, right, bottom)
    end
    label.Parent = parent
    return label
end
return NineSlice
