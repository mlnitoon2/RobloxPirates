local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local NativeGeometry = require(script.Parent.NativeGeometry)
local WeaponArt = require(script.Parent.WeaponArt)
local PlacementPreview = {}
PlacementPreview.__index = PlacementPreview
local GREEN = Color3.fromRGB(112, 239, 99)
local RED = Color3.fromRGB(220, 43, 37)

function PlacementPreview.new(parent, resources)
    return setmetatable(
        { parent = parent, resources = resources, tiles = {}, occupied = {} },
        PlacementPreview
    )
end

local function hide(lines)
    for _, line in lines do
        line.Visible = false
    end
end

function PlacementPreview:hide()
    hide(self.tiles)
    hide(self.occupied)
    if self.ghost then
        self.ghost:destroy()
        self.ghost = nil
    end
    if self.backGhost then
        self.backGhost:destroy()
        self.backGhost = nil
    end
    WeaponArt.destroy(self.attachments)
    self.attachments = nil
    self.ghostKey = nil
end

local function drawFootprint(self, list, index, ocean, origin, cells, color, z, thickness)
    for _, segment in NativeGeometry.footprintSegments(cells) do
        index += 1
        local line = list[index]
        if not line then
            line = Instance.new("Frame")
            line.Name = "PlacementEdge"
            line.BorderSizePixel = 0
            line.AnchorPoint = Vector2.new(0.5, 0.5)
            line.Parent = self.parent
            list[index] = line
        end
        local a = ocean:WorldToScreen(origin + Vector2.new(segment[1], segment[2]))
        local b = ocean:WorldToScreen(origin + Vector2.new(segment[3], segment[4]))
        local d = b - a
        local mid = (a + b) * 0.5
        line.Position = UDim2.fromOffset(mid.X, mid.Y)
        line.Size = UDim2.fromOffset(d.Magnitude + thickness * 0.5, thickness)
        line.Rotation = math.deg(math.atan2(d.Y, d.X))
        line.BackgroundColor3 = color
        line.BackgroundTransparency = 0.06
        line.ZIndex = z
        line.Visible = true
    end
    return index
end

function PlacementPreview:show(fleet, ocean, definition, worldPosition, ignoredId)
    hide(self.tiles)
    hide(self.occupied)
    if not definition then
        self:hide()
        return false
    end
    local occupied = 0
    for _, raft in fleet.rafts do
        for id, part in raft.components do
            if id ~= ignoredId then
                occupied = drawFootprint(
                    self,
                    self.occupied,
                    occupied,
                    ocean,
                    raft.position + part.position,
                    part.definition.cells,
                    part.state == 2 and Color3.fromRGB(255, 76, 22) or RED,
                    160,
                    2.5
                )
            end
        end
    end
    local cx, cy = NativeGeometry.footprintCenter(definition.cells)
    local anchor = definition.type == 1 and worldPosition - Vector2.new(cx, cy)
        or worldPosition - Vector2.new(2.5, 2.5)
    local raft, position = fleet:hit(anchor)
    local valid = false
    local origin, footprint
    if definition.type == 1 then
        origin = raft and raft.position + position
            or Vector2.new(math.round(anchor.X), math.round(anchor.Y))
        footprint = definition.cells
        valid = raft ~= nil and raft:CanAddObject(definition, position, ignoredId)
    else
        origin = raft and raft.position or position * 6
        footprint = {}
        for y = 0, 5 do
            for x = 0, 5 do
                table.insert(footprint, Vector2.new(x, y))
            end
        end
        if not raft then
            for _, existing in fleet.rafts do
                local delta = existing.position / 6 - position
                if existing.state == 0 and math.abs(delta.X) + math.abs(delta.Y) == 1 then
                    valid = true
                end
            end
        end
    end
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    drawFootprint(self, self.tiles, 0, ocean, origin, footprint, valid and GREEN or RED, 170, 3)
    for _, offset in footprint do
        minX = math.min(minX, offset.X)
        minY = math.min(minY, offset.Y)
        maxX = math.max(maxX, offset.X)
        maxY = math.max(maxY, offset.Y)
    end
    local asset = definition.asset
    local key = asset .. tostring(definition.flipped)
    if self.ghostKey ~= key then
        if self.ghost then
            self.ghost:destroy()
        end
        self.ghost = nil
        if self.backGhost then
            self.backGhost:destroy()
            self.backGhost = nil
        end
        WeaponArt.destroy(self.attachments)
        self.attachments = nil
        self.ghostKey = key
        if asset:match("%.bin$") then
            local group = self.resources.data.animations[asset]
            local comp = NativeGeometry.idleComposition(group)
            if group and not comp then
                for _, c in group do
                    comp = c
                    break
                end
            end
            if comp then
                self.ghost = Hydra.AEAnim.new(self.parent, self.resources, comp, group)
                self.ghost:setMuted(true)
                self.ghost.hflip = definition.flipped == 1
                self.attachments = WeaponArt.create(self.parent, self.resources, definition.id)
                local backAsset = NativeGeometry.backAnimationPath(asset)
                if backAsset then
                    local bg = self.resources.data.animations[backAsset]
                    if bg and bg.idle then
                        self.backGhost = Hydra.AEAnim.new(self.parent, self.resources, bg.idle, bg)
                        self.backGhost:setMuted(true)
                        self.backGhost.hflip = definition.flipped == 1
                    end
                end
            end
        else
            local cell = self.resources:raw(asset:gsub("%.pvr$", ".png"))
            if cell then
                self.ghost = Hydra.Sprite.new(self.parent, self.resources)
                self.ghost:setCell(cell)
            end
        end
    end
    local ghost = self.ghost
    if ghost and minX < math.huge then
        local center =
            ocean:WorldToScreen(origin + Vector2.new((minX + maxX) / 2, (minY + maxY) / 2))
        if ghost.comp then
            ghost.scale = ocean.unit * ocean.zoom / 32
            ghost.origin = center
                - Vector2.new(
                    ghost.comp.width * ghost.scale / 2,
                    ghost.comp.height * ghost.scale / 2 + 24 * ghost.scale
                )
            ghost.z = 130
            ghost:seek(0)
            if self.attachments then
                WeaponArt.pose(
                    self.attachments,
                    ghost,
                    ocean,
                    center,
                    definition.flipped == 1,
                    true
                )
            end
            if self.backGhost then
                local back = self.backGhost
                back.scale = ghost.scale
                back.origin = center
                    - Vector2.new(
                        back.comp.width * back.scale / 2,
                        back.comp.height * back.scale / 2 + 24 * back.scale
                    )
                back.z = ghost.z - #(back.comp.layers or {}) - 1
                back:seek(0)
            end
        elseif ghost.cell then
            local c = ghost.cell
            local scale = definition.type == 0 and ocean.unit * 6 * ocean.zoom / 192
                or ocean.unit * ocean.zoom / 32
            local w, h = (c.ow or c.w) * scale, (c.oh or c.h) * scale
            ghost:pose(
                center.X + (definition.flipped == 1 and w / 2 or -w / 2),
                center.Y - h / 2,
                definition.flipped == 1 and -scale or scale,
                scale,
                0,
                0.8,
                130
            )
        end
    end
    return valid, raft, position
end

function PlacementPreview:destroy()
    self:hide()
    for _, list in { self.tiles, self.occupied } do
        for _, line in list do
            line:Destroy()
        end
    end
end
return PlacementPreview
