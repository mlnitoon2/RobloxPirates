local PlacementPreview = {}
PlacementPreview.__index = PlacementPreview

local VALID_COLOR = Color3.fromRGB(98, 219, 103)
local INVALID_COLOR = Color3.fromRGB(231, 66, 55)

function PlacementPreview.new(parent, resources)
    return setmetatable({ parent = parent, resources = resources, tiles = {} }, PlacementPreview)
end

function PlacementPreview:hide()
    for _, tile in self.tiles do
        tile.gui.Visible = false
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
            local frame = Instance.new("Frame")
            frame.Name = "PlacementCell"
            frame.BorderSizePixel = 0
            frame.AnchorPoint = Vector2.new(0.5, 0.5)
            frame.Rotation = 45
            frame.ZIndex = 110
            frame.Parent = self.parent
            tile = { gui = frame }
            self.tiles[index] = tile
        end

        local center = ocean:WorldToScreen(origin + offset)
        local size = ocean.unit * ocean.zoom * 0.8
        tile.gui.Position = UDim2.fromOffset(center.X, center.Y)
        tile.gui.Size = UDim2.fromOffset(size, size)
        tile.gui.BackgroundColor3 = color
        tile.gui.BackgroundTransparency = 0.45
        tile.gui.Visible = true
    end

    return valid
end

function PlacementPreview:destroy()
    for _, tile in self.tiles do
        tile.gui:Destroy()
    end
    table.clear(self.tiles)
end

return PlacementPreview
