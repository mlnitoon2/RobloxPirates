local Picking = require(script.Parent.Picking)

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
    if self.cell ~= cell then
        self.cell = cell
        self.alphaMask = cell and self.resources:alphaMask(cell.image)
        self.poseCell = nil
    end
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
    self.flipX, self.flipY = sx < 0, sy < 0
    if not c or c.w <= 0 or c.h <= 0 then
        return
    end
    if
        self.animationSprite
        and self.poseCell == c
        and self.px == x
        and self.py == y
        and self.psx == sx
        and self.psy == sy
        and self.pr == rotation
        and self.pa == opacity
        and self.pz == z
        and self.pc == color
    then
        self.gui.Visible = self.gui.Image ~= "" and (opacity or 1) > 0 and sx ~= 0 and sy ~= 0
        return
    end
    self.poseCell, self.px, self.py, self.psx, self.psy, self.pr, self.pa, self.pz, self.pc =
        c, x, y, sx, sy, rotation, opacity, z, color
    local angle = math.rad(rotation or 0)
    local dx = ((c.ox or 0) + c.w / 2) * sx
    local dy = ((c.oy or 0) + c.h / 2) * sy
    local g = self.gui
    local cosine, sine = math.cos(angle), math.sin(angle)
    self.matrix = { cosine * sx, sine * sx, -sine * sy, cosine * sy, x, y }
    g.Position = UDim2.fromOffset(x + dx * cosine - dy * sine, y + dx * sine + dy * cosine)
    g.Size = UDim2.fromOffset(c.w * math.abs(sx), c.h * math.abs(sy))
    g.Rotation = rotation or 0
    g.ImageRectOffset =
        Vector2.new((c.x or 0) + (sx < 0 and c.w or 0), (c.y or 0) + (sy < 0 and c.h or 0))
    g.ImageRectSize = Vector2.new(sx < 0 and -c.w or c.w, sy < 0 and -c.h or c.h)
    g.ImageTransparency = 1 - math.clamp(opacity or 1, 0, 1)
    g.ImageColor3 = color or Color3.new(1, 1, 1)
    g.ZIndex = math.max(1, z or 1)
    g.Visible = g.Image ~= "" and g.ImageTransparency < 1 and sx ~= 0 and sy ~= 0
end

function Sprite:SetPickID(id)
    self.pickID = id
end

function Sprite:GetPickID()
    return self.pickID or 0
end

function Sprite:containsPoint(point)
    local cell = self.cell
    if not cell or not self.matrix or not self.gui.Visible or self.gui.ImageTransparency >= 1 then
        return false
    end
    local u, v = Picking.localPoint(self.matrix, point.X, point.Y)
    if u == nil then
        return false
    end
    u, v = u - (cell.ox or 0), v - (cell.oy or 0)
    if u < 0 or v < 0 or u >= cell.w or v >= cell.h then
        return false
    end
    return Picking.alphaAt(self.alphaMask, (cell.x or 0) + u, (cell.y or 0) + v)
end

-- Screen-space picking respects ancestor visibility and axis-aligned clips.

function Sprite:hitTest(screenPoint)
    local gui = self.gui
    if
        not gui.Visible
        or gui.ImageTransparency >= 1
        or gui.AbsoluteSize.X <= 0
        or gui.AbsoluteSize.Y <= 0
    then
        return false
    end
    local ancestor = gui.Parent
    while ancestor do
        if ancestor:IsA("GuiObject") then
            if not ancestor.Visible then
                return false
            end
            if ancestor.ClipsDescendants then
                local point, size = ancestor.AbsolutePosition, ancestor.AbsoluteSize
                if
                    screenPoint.X < point.X
                    or screenPoint.Y < point.Y
                    or screenPoint.X >= point.X + size.X
                    or screenPoint.Y >= point.Y + size.Y
                then
                    return false
                end
            end
        elseif ancestor:IsA("ScreenGui") and not ancestor.Enabled then
            return false
        end
        ancestor = ancestor.Parent
    end
    local half = gui.AbsoluteSize / 2
    local delta = screenPoint - (gui.AbsolutePosition + half)
    local angle = math.rad(gui.AbsoluteRotation)
    local x = delta.X * math.cos(angle) + delta.Y * math.sin(angle)
    local y = -delta.X * math.sin(angle) + delta.Y * math.cos(angle)
    if math.abs(x) >= half.X or math.abs(y) >= half.Y then
        return false
    end
    local cell = self.cell
    if not cell then
        return false
    end
    local u, v =
        math.floor((x + half.X) / gui.AbsoluteSize.X * cell.w),
        math.floor((y + half.Y) / gui.AbsoluteSize.Y * cell.h)
    if self.flipX then
        u = cell.w - 1 - u
    end
    if self.flipY then
        v = cell.h - 1 - v
    end
    return Picking.alphaAt(self.alphaMask, (cell.x or 0) + u, (cell.y or 0) + v)
end

function Sprite:destroy()
    self.gui:Destroy()
end
return Sprite
