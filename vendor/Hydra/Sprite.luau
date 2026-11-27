local Sprite = {}
Sprite.__index = Sprite

function Sprite.new(parent, resources)
    local image = Instance.new("ImageLabel")
    image.BackgroundTransparency = 1
    image.AnchorPoint = Vector2.new(0.5, 0.5)
    image.ScaleType = Enum.ScaleType.Stretch
    image.Parent = parent
    return setmetatable({ gui = image, resources = resources }, Sprite)
end

function Sprite:setCell(cell)
    self.cell = cell
    local gui = self.gui
    if not cell or cell.w <= 0 or cell.h <= 0 then
        gui.Visible = false
        return false
    end
    local uri = self.resources:image(cell.image)
    if gui.Image ~= uri then
        gui.Image = uri
    end
    if self.lastCell ~= cell then
        gui.ImageRectOffset = Vector2.new(cell.x or 0, cell.y or 0)
        gui.ImageRectSize = Vector2.new(cell.w, cell.h)
        self.lastCell = cell
    end
    gui.Visible = uri ~= ""
    return gui.Visible
end

function Sprite:pose(x, y, sx, sy, rotation, opacity, z, color)
    local c = self.cell
    if not c or c.w <= 0 or c.h <= 0 then
        return
    end
    local angle = math.rad(rotation or 0)
    local dx = ((c.ox or 0) + c.w / 2) * sx
    local dy = ((c.oy or 0) + c.h / 2) * sy
    local g = self.gui
    g.Position = UDim2.fromOffset(
        x + dx * math.cos(angle) - dy * math.sin(angle),
        y + dx * math.sin(angle) + dy * math.cos(angle)
    )
    g.Size = UDim2.fromOffset(c.w * math.abs(sx), c.h * math.abs(sy))
    g.Rotation = rotation or 0
    g.ImageRectOffset =
        Vector2.new((c.x or 0) + (sx < 0 and c.w or 0), (c.y or 0) + (sy < 0 and c.h or 0))
    g.ImageRectSize = Vector2.new(sx < 0 and -c.w or c.w, sy < 0 and -c.h or c.h)
    g.ImageTransparency = 1 - math.clamp(opacity or 1, 0, 1)
    g.ImageColor3 = color or Color3.new(1, 1, 1)
    g.ZIndex = math.max(1, z or 1)
    g.Visible = g.Image ~= "" and opacity ~= 0
end

function Sprite:destroy()
    self.gui:Destroy()
end
return Sprite
