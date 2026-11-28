local Raft = require(script.Parent.Raft)
local RaftRenderer = require(script.Parent.RaftRenderer)
local Widgets = require(script.Parent.Widgets)
local FleetView = {}
FleetView.__index = FleetView

function FleetView.new(parent, resources, catalogue, zOffset)
    return setmetatable({
        parent = parent,
        resources = resources,
        catalogue = catalogue,
        zOffset = zOffset or 0,
        rafts = {},
        renderers = {},
        debug = {},
    }, FleetView)
end

function FleetView:load(data)
    local nextRafts = {}
    for _, row in ipairs(data.rafts) do
        local r =
            Raft.new(row.user_raft_id, Vector2.new(row.pos_x * 6, row.pos_y * 6), row.current_bp)
        r.definition = self.catalogue.objects[row.raft_id]
        r.maxBP = r.definition and r.definition.bp or row.current_bp
        r.state = row.state
        r.finish_at = row.finish_at
        for _, p in ipairs(row.components) do
            local definition = self.catalogue.objects[p.component_id]
            if definition then
                if p.flipped == 1 then
                    definition = table.clone(definition)
                    definition.cells = {}
                    for _, point in ipairs(self.catalogue.objects[p.component_id].cells) do
                        table.insert(definition.cells, Vector2.new(point.Y, point.X))
                    end
                end
                local position = Vector2.new(p.pos_x, p.pos_y)
                -- Snapshots reflect server state even when a raft is destroyed.
                r.grid:addObject(p.user_raft_component_id, definition.cells, position)
                r.components[p.user_raft_component_id] = {
                    id = p.user_raft_component_id,
                    definition = definition,
                    position = position,
                    bp = p.current_bp,
                    state = p.state,
                    flipped = p.flipped,
                    finish_at = p.finish_at,
                    dive_finish = (data.active_dives or {})[tostring(row.user_raft_id) .. ":" .. tostring(
                        p.user_raft_component_id
                    )],
                }
            end
        end
        nextRafts[r.id] = r
    end
    for id, renderer in pairs(self.renderers) do
        if not nextRafts[id] then
            renderer:destroy()
            self.renderers[id] = nil
        end
    end
    self.rafts = nextRafts
end

function FleetView:draw(ocean, grid, placing)
    local seen = {}
    local points = 0
    local ordered = {}
    for _, raft in self.rafts do
        table.insert(ordered, raft)
    end
    table.sort(ordered, function(a, b)
        local da, db = a.position.X + a.position.Y, b.position.X + b.position.Y
        if da == db then
            return a.position.X < b.position.X
        end
        return da < db
    end)
    local depths, componentDepths = {}, {}
    for _, r in ordered do
        componentDepths[r.id] = {}
        for id, part in r.components do
            local depth = r.position.X + r.position.Y + part.position.X + part.position.Y
            for _, p in part.definition.cells do
                depth = math.max(
                    depth,
                    r.position.X + r.position.Y + part.position.X + part.position.Y + p.X + p.Y
                )
            end
            table.insert(depths, { raft = r.id, id = id, depth = depth })
        end
    end
    table.sort(depths, function(a, b)
        if a.depth == b.depth then
            return a.id < b.id
        end
        return a.depth < b.depth
    end)
    local depthLimit = self.zOffset > 0 and 85 or 116
    local span = math.max(1, math.floor(depthLimit / math.max(1, #depths)))
    for index, p in depths do
        componentDepths[p.raft][p.id] = math.min(depthLimit - 1, (index - 1) * span)
    end
    for index, r in ordered do
        local id = r.id
        local renderer = self.renderers[id]
        if not renderer then
            renderer = RaftRenderer.new(self.parent, self.resources, self.zOffset)
            self.renderers[id] = renderer
        end
        renderer.basePriority = 5 + math.floor(24 * (index - 1) / math.max(1, #ordered - 1))
        renderer.dense = #depths >= 40
        renderer.enemy = self.enemy == true
        renderer.componentDepth = componentDepths[r.id]
        renderer.componentSpan = span
        renderer.showGrid = grid
        renderer.hideComponents = placing == true
        local artwork, covered = renderer:draw(r, ocean)
        points += r:GetBattlePoints()
        if not artwork then
            local size = ocean.unit * ocean.zoom
            for y = 0, 5 do
                for x = 0, 5 do
                    local pos = Vector2.new(x, y)
                    local partId = r.grid:getObjectAt(pos)
                    -- The original raft_grid and raft_topgrid already show
                    -- all 36 cells. Never draw the extra square debug grid over them.
                    do
                        local key = id .. ":" .. x .. ":" .. y
                        seen[key] = true
                        local cell = self.debug[key]
                        if not cell then
                            cell = Widgets.frame(
                                self.parent,
                                "GridCell",
                                0,
                                0,
                                20,
                                20,
                                Color3.fromRGB(115, 81, 50),
                                10
                            )
                            cell.AnchorPoint = Vector2.new(0.5, 0.5)
                            cell.Rotation = 45
                            self.debug[key] = cell
                        end
                        local center = ocean:WorldToScreen(r.position + pos)
                        cell.Position = UDim2.fromOffset(center.X, center.Y)
                        cell.Size = UDim2.fromOffset(size * 0.8, size * 0.8)
                        cell.BackgroundColor3 = partId ~= 0 and Color3.fromRGB(100, 130, 140)
                            or Color3.fromRGB(115, 81, 50)
                        cell.BackgroundTransparency = grid and 0.45 or 0
                        cell.ZIndex = self.zOffset + 10 + x + y
                    end
                end
            end
        end
    end
    for key, cell in pairs(self.debug) do
        if not seen[key] then
            cell:Destroy()
            self.debug[key] = nil
        end
    end
    return points
end

function FleetView:center()
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for _, raft in self.rafts do
        minX, minY = math.min(minX, raft.position.X), math.min(minY, raft.position.Y)
        maxX, maxY = math.max(maxX, raft.position.X + 5), math.max(maxY, raft.position.Y + 5)
    end
    if minX == math.huge then
        return Vector2.new(3, 3)
    end
    return Vector2.new((minX + maxX) / 2, (minY + maxY) / 2)
end

function FleetView:hit(world)
    local x, y = math.floor(world.X + 0.5), math.floor(world.Y + 0.5)
    for _, r in pairs(self.rafts) do
        local p = Vector2.new(x, y) - r.position
        if p.X >= 0 and p.X < 6 and p.Y >= 0 and p.Y < 6 then
            return r, p, r.grid:getObjectAt(p)
        end
    end
    return nil, Vector2.new(math.floor(x / 6), math.floor(y / 6)), 0
end

function FleetView:pickComponent(screenPoint)
    local selectedRaft, selectedPart, priority
    for raftId, renderer in self.renderers do
        local partId, z = renderer:pickComponent(screenPoint)
        local raft = self.rafts[raftId]
        if partId and raft and raft.components[partId] and (not priority or z > priority) then
            selectedRaft, selectedPart, priority = raft, partId, z
        end
    end
    if selectedRaft then
        return selectedRaft, selectedPart
    end
end

function FleetView:diver()
    for _, r in pairs(self.rafts) do
        if r.state ~= 0 then
            continue
        end
        for id, c in pairs(r.components) do
            if c.definition.id == 3 and c.state == 0 then
                return r.id, id
            end
        end
    end
end

function FleetView:destroy()
    for _, r in pairs(self.renderers) do
        r:destroy()
    end
    for _, cell in pairs(self.debug) do
        cell:Destroy()
    end
    table.clear(self.renderers)
    table.clear(self.debug)
end
return FleetView
