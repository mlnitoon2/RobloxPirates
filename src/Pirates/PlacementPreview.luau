local PlacementPreview = {}
PlacementPreview.__index = PlacementPreview

local VALID_COLOR = Color3.fromRGB(98, 219, 103)
local INVALID_COLOR = Color3.fromRGB(231, 66, 55)

function PlacementPreview.new(parent)
    return setmetatable({ parent = parent, tiles = {} }, PlacementPreview)
end

function PlacementPreview:hide()
    for _, tile in self.tiles do
        for _, line in tile.lines do
            line.Visible = false
        end
    end
end

function PlacementPreview:show(fleet, ocean, definition, worldPosition, ignoredId)
    self:hide()
    if not definition then
        return false
    end

    local raft, position = fleet:hit(worldPosition)
    local valid = false
    local origin
    local footprint

    if definition.type == 1 and raft then
        origin = raft.position + position
        footprint = definition.cells
        valid = raft.state == 0 and raft:CanAddObject(definition, position, ignoredId)
    elseif definition.type == 0 and not raft then
        origin = position * 6
        footprint = {}
        for y = 0, 5 do
            for x = 0, 5 do
                table.insert(footprint, Vector2.new(x, y))
            end
        end
        for _, existing in fleet.rafts do
            local delta = existing.position / 6 - position
            if existing.state == 0 and math.abs(delta.X) + math.abs(delta.Y) == 1 then
                valid = true
            end
        end
    else
        return false
    end

    local color = valid and VALID_COLOR or INVALID_COLOR

    for index, offset in footprint do
        local tile = self.tiles[index]
        if not tile then
            tile = { lines = {} }
            for i = 1, 4 do
                local line = Instance.new("Frame")
                line.Name = "PlacementEdge"
                line.BorderSizePixel = 0
                line.AnchorPoint = Vector2.new(0.5, 0.5)
                line.ZIndex = 110
                line.Parent = self.parent
                tile.lines[i] = line
            end
            self.tiles[index] = tile
        end
        -- Integer world coordinates are tile centers, not their corners.
        local p = origin + offset - Vector2.new(0.5, 0.5)
        local corners = {
            ocean:WorldToScreen(p),
            ocean:WorldToScreen(p + Vector2.new(1, 0)),
            ocean:WorldToScreen(p + Vector2.new(1, 1)),
            ocean:WorldToScreen(p + Vector2.new(0, 1)),
        }
        for i, line in tile.lines do
            local a, b = corners[i], corners[i % 4 + 1]
            local d = b - a
            local mid = (a + b) * 0.5
            line.Position = UDim2.fromOffset(mid.X, mid.Y)
            line.Size = UDim2.fromOffset(d.Magnitude, 1.5)
            line.Rotation = math.deg(math.atan2(d.Y, d.X))
            line.BackgroundColor3 = color
            line.BackgroundTransparency = 0.15
            line.Visible = true
        end
    end

    return valid
end

function PlacementPreview:destroy()
    for _, tile in self.tiles do
        for _, line in tile.lines do
            line:Destroy()
        end
    end
    table.clear(self.tiles)
end

return PlacementPreview
