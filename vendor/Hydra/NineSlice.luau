local NineSlice = {}
NineSlice.__index = NineSlice

-- Explicit atlas rectangles avoid Roblox SliceCenter interpreting the full texture.

function NineSlice.new(parent, resources, cell, border, width, height, zIndex)
    local frame = Instance.new("Frame")
    frame.Name = "NineSlice"
    frame.BackgroundTransparency = 1
    frame.BorderSizePixel = 0
    frame.ZIndex = zIndex or 1
    frame.Parent = parent

    local self = setmetatable({
        gui = frame,
        resources = resources,
        border = border,
        width = width,
        height = height,
        pieces = {},
        tint = Color3.new(1, 1, 1),
        visible = true,
    }, NineSlice)

    for index = 1, 9 do
        local piece = Instance.new("ImageLabel")
        piece.BackgroundTransparency = 1
        piece.BorderSizePixel = 0
        piece.ScaleType = Enum.ScaleType.Stretch
        piece.ZIndex = frame.ZIndex
        piece.Parent = frame
        self.pieces[index] = piece
    end

    self:setCell(cell)
    return self
end

function NineSlice:setCell(cell)
    self.cell = cell

    if not cell or cell.w <= 0 or cell.h <= 0 then
        self.gui.Visible = false
        return false
    end

    self.image = self.resources:image(cell.image)
    self:resize(self.width, self.height)
    self.gui.Visible = self.visible and self.image ~= ""
    return self.image ~= ""
end

function NineSlice:resize(width, height)
    self.width, self.height = math.max(0, width), math.max(0, height)
    self.gui.Size = UDim2.fromOffset(self.width, self.height)

    local cell, border = self.cell, self.border
    if not cell or cell.w <= 0 or cell.h <= 0 then
        return
    end

    local left = math.clamp(border.left or 0, 0, cell.w)
    local right = math.clamp(border.right or 0, 0, cell.w - left)
    local top = math.clamp(border.top or 0, 0, cell.h)
    local bottom = math.clamp(border.bottom or 0, 0, cell.h - top)

    local horizontalScale = left + right > 0 and math.min(1, self.width / (left + right)) or 1
    local verticalScale = top + bottom > 0 and math.min(1, self.height / (top + bottom)) or 1

    local sourceX = { 0, left, cell.w - right, cell.w }
    local sourceY = { 0, top, cell.h - bottom, cell.h }
    local destinationX =
        { 0, left * horizontalScale, self.width - right * horizontalScale, self.width }
    local destinationY =
        { 0, top * verticalScale, self.height - bottom * verticalScale, self.height }

    for row = 1, 3 do
        for column = 1, 3 do
            local piece = self.pieces[(row - 1) * 3 + column]
            local sourceWidth = sourceX[column + 1] - sourceX[column]
            local sourceHeight = sourceY[row + 1] - sourceY[row]
            local pieceWidth = destinationX[column + 1] - destinationX[column]
            local pieceHeight = destinationY[row + 1] - destinationY[row]

            piece.Image = self.image
            piece.ImageColor3 = self.tint
            piece.ImageRectOffset =
                Vector2.new((cell.x or 0) + sourceX[column], (cell.y or 0) + sourceY[row])
            piece.ImageRectSize = Vector2.new(sourceWidth, sourceHeight)
            piece.Position = UDim2.fromOffset(destinationX[column], destinationY[row])
            piece.Size = UDim2.fromOffset(pieceWidth, pieceHeight)
            piece.Visible = sourceWidth > 0
                and sourceHeight > 0
                and pieceWidth > 0
                and pieceHeight > 0
        end
    end
end

function NineSlice:setVisible(visible)
    self.visible = visible
    self.gui.Visible = visible and self.image ~= nil and self.image ~= ""
end

function NineSlice:setColor(color)
    self.tint = color
    for _, piece in self.pieces do
        piece.ImageColor3 = color
    end
end

function NineSlice:destroy()
    self.gui:Destroy()
end

return NineSlice
