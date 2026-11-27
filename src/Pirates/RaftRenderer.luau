local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local RaftRenderer = {}
RaftRenderer.__index = RaftRenderer

function RaftRenderer.new(parent, resources)
    return setmetatable(
        { parent = parent, resources = resources, sprites = {}, animations = {}, showGrid = false },
        RaftRenderer
    )
end

function RaftRenderer:draw(raft, ocean)
    local seen, seenAnimations = {}, {}
    local function drawCell(key, cell, center, scale, z)
        if not cell or cell.w <= 0 or cell.h <= 0 then
            return false
        end
        seen[key] = true
        local s = self.sprites[key]
        if not s then
            s = Hydra.Sprite.new(self.parent, self.resources)
            self.sprites[key] = s
        end
        if not s:setCell(cell) then
            return false
        end
        s:pose(
            center.X - (cell.ow or cell.w) * scale / 2,
            center.Y - (cell.oh or cell.h) * scale / 2,
            scale,
            scale,
            0,
            1,
            z
        )
        return true
    end
    local center = ocean:WorldToScreen(raft.position + Vector2.new(2.5, 2.5))
    local scale = ocean.unit * 6 * ocean.zoom / 192
    local base =
        self.resources:raw(raft.definition and raft.definition.asset or "gfx/rafts/raft_core.png")
    local visible = drawCell("core", base, center, scale, 5)
    if not visible then
        visible = drawCell("wood", self.resources:raw("gfx/rafts/raft_wood.png"), center, scale, 5)
    end
    if self.showGrid then
        drawCell("grid", self.resources:raw("gfx/rafts/raft_grid.png"), center, scale, 6)
        drawCell("topgrid", self.resources:raw("gfx/rafts/raft_topgrid.png"), center, scale, 7)
    end
    local covered = {}
    for id, c in pairs(raft.components) do
        local p = ocean:WorldToScreen(raft.position + c.position)
        local cell
        local asset = c.definition.asset
        if asset and asset:match("%.bin$") then
            local group = (self.resources.data.animations or {})[asset]
            local comp = group and (group.idle or group.Idle or group["idle_front"])
            if not comp and group then
                local names = {}
                for name in pairs(group) do
                    table.insert(names, name)
                end
                table.sort(names)
                comp = group[names[1]]
            end
            if comp then
                seenAnimations[id] = true
                local a = self.animations[id]
                if not a then
                    a = Hydra.AEAnim.new(self.parent, self.resources, comp, group)
                    self.animations[id] = a
                    a:play()
                end
                a.scale = ocean.zoom * 0.5
                a.origin = p
                    - Vector2.new(
                        comp.width * a.scale / 2,
                        comp.height * a.scale / 2 + 12 * ocean.zoom
                    )
                a.z = 40 + (c.position.X + c.position.Y) * 10
                a:seek(a.time)
                for _, sprite in ipairs(a.sprites) do
                    if sprite.gui.Visible then
                        covered[id] = true
                        break
                    end
                end
            end
        elseif asset then
            cell = self.resources:raw(asset)
            if
                cell
                and cell.w > 0
                and drawCell(
                    "part" .. id,
                    cell,
                    p,
                    ocean.zoom,
                    40 + (c.position.X + c.position.Y) * 10
                )
            then
                covered[id] = true
            end
        end
    end
    for key, s in pairs(self.sprites) do
        if not seen[key] then
            s:destroy()
            self.sprites[key] = nil
        end
    end
    for key, a in pairs(self.animations) do
        if not seenAnimations[key] then
            a:destroy()
            self.animations[key] = nil
        end
    end
    return visible, covered
end

function RaftRenderer:destroy()
    for _, a in pairs(self.animations) do
        a:destroy()
    end
    for _, s in pairs(self.sprites) do
        s:destroy()
    end
    table.clear(self.animations)
    table.clear(self.sprites)
end
return RaftRenderer
