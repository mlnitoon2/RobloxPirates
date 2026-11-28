local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)
local NativeGeometry = require(script.Parent.NativeGeometry)
local WeaponArt = require(script.Parent.WeaponArt)
local ConstructionArt = require(script.Parent.ConstructionArt)
local RaftRenderer = {}
RaftRenderer.__index = RaftRenderer

local RAFT_CELLS = {}
for y = 0, 5 do
    for x = 0, 5 do
        table.insert(RAFT_CELLS, Vector2.new(x, y))
    end
end

function RaftRenderer.new(parent, resources, zOffset)
    return setmetatable({
        parent = parent,
        resources = resources,
        sprites = {},
        animations = {},
        backAnimations = {},
        attachments = {},
        timers = {},
        construction = ConstructionArt.new(parent, resources),
        showGrid = false,
        zOffset = zOffset or 0,
    }, RaftRenderer)
end

function RaftRenderer:draw(raft, ocean)
    local seen, seenAnimations = {}, {}
    local seenBack = {}
    local seenTimers = {}
    self.construction:begin()
    local function drawCell(key, cell, center, scale, z, topLeft)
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
            topLeft and center.X or center.X - (cell.ow or cell.w) * scale / 2,
            topLeft and center.Y or center.Y - (cell.oh or cell.h) * scale / 2,
            scale,
            scale,
            0,
            1,
            z + self.zOffset
        )
        return true
    end
    local center = ocean:WorldToScreen(raft.position + Vector2.new(2.5, 2.5))
    local scale = ocean.unit * 6 * ocean.zoom / 192
    local base =
        self.resources:raw(raft.definition and raft.definition.asset or "gfx/rafts/raft_core.png")
    local originX, originY = NativeGeometry.raftOrigin(center.X, center.Y, scale)
    local origin = Vector2.new(originX, originY)
    local baseZ = self.basePriority or 5
    local visible = drawCell("core", base, origin, scale, baseZ, true)
    if not visible then
        visible = drawCell(
            "wood",
            self.resources:raw("gfx/rafts/raft_wood.png"),
            origin,
            scale,
            baseZ,
            true
        )
    end
    -- Keep a known-good hull under optional enemy artwork. A registered
    -- asset ID does not guarantee that the image has loaded or is permitted.
    if self.enemy and raft.definition and raft.definition.id == 5 and base and raft.state ~= 2 then
        if self.enemyWoodPath == nil then
            self.enemyWoodPath = false
            for _, path in
                {
                    "gfx/rafts/enemyraft_wood.png",
                    "gfx/rafts/enemyraft_wood.pvr",
                    "gfx/rafts/raft_wood_enemy.png",
                    "gfx/rafts/enemy_raft_wood.png",
                }
            do
                if self.resources:image(path) ~= "" then
                    self.enemyWoodPath = path
                    break
                end
            end
            if not self.enemyWoodPath then
                for path in self.resources.lowerIds do
                    if
                        path:match("enemyraft_wood%.")
                        or path:match("enemy_raft_wood%.")
                        or path:match("raft_wood_enemy%.")
                    then
                        if self.resources:image(path) ~= "" then
                            self.enemyWoodPath = path
                            break
                        end
                    end
                end
            end
        end
        if self.enemyWoodPath then
            if not self.enemyWoodCell then
                -- Standalone texture; use the regular hull's geometry, not
                -- a potentially absent or incorrect imported crop.
                local cell = table.clone(base)
                cell.image = self.enemyWoodPath
                self.enemyWoodCell = cell
            end
            if drawCell("enemyWood", self.enemyWoodCell, origin, scale, baseZ + 1, true) then
                local gui = self.sprites.enemyWood.gui
                gui.ImageRectOffset = Vector2.zero
                gui.ImageRectSize = Vector2.zero
            end
        end
    end
    if raft.state == 2 then
        local damaged = self.resources:cell(
            self.enemy and "xml_resources/texture_busted_raft_enemy.xml"
                or "xml_resources/texture_busted_raft.xml",
            self.enemy and "enemy_busted_raft_01" or "busted_raft_01"
        )
        if not damaged or self.resources:image(damaged.image) == "" then
            damaged = self.resources:cell("xml_resources/texture_busted_raft.xml", "busted_raft_01")
        end
        if
            drawCell("damagedRaft", damaged, center, scale, baseZ + 2)
            and self.sprites.damagedRaft.gui.IsLoaded
        then
            if self.sprites.core then
                self.sprites.core.gui.Visible = false
            end
            if self.sprites.wood then
                self.sprites.wood.gui.Visible = false
            end
        end
    end
    if
        self.showGrid
        and not (raft.definition and raft.definition.asset == "gfx/rafts/raft_core_water.png")
    then
        drawCell("grid", self.resources:raw("gfx/rafts/raft_grid.png"), origin, scale, 31, true)
        drawCell(
            "topgrid",
            self.resources:raw("gfx/rafts/raft_topgrid.png"),
            origin,
            scale,
            32,
            true
        )
    end
    local covered = {}
    local depths = self.componentDepth or {}
    local span = self.componentSpan
    if not span then
        local ordered = {}
        for id, c in raft.components do
            table.insert(ordered, { id = id, depth = c.position.X + c.position.Y })
        end
        table.sort(ordered, function(a, b)
            if a.depth == b.depth then
                return a.id < b.id
            end
            return a.depth < b.depth
        end)
        span = math.max(1, math.floor(65 / math.max(1, #ordered)))
        for i, item in ordered do
            depths[item.id] = math.min(64, (i - 1) * span)
        end
    end
    for id, c in pairs(raft.components) do
        local depthZ = 42 + (depths[id] or 0)
        if self.hideComponents and c.state == 0 and c.bp >= c.definition.bp then
            continue
        end
        -- Center multi-cell art on its occupied footprint rather than its first cell.
        local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
        for _, cell in c.definition.cells do
            minX = math.min(minX, cell.X)
            minY = math.min(minY, cell.Y)
            maxX = math.max(maxX, cell.X)
            maxY = math.max(maxY, cell.Y)
        end
        local offset = minX == math.huge and Vector2.zero
            or Vector2.new((minX + maxX) / 2, (minY + maxY) / 2)
        local p = ocean:WorldToScreen(raft.position + c.position + offset)
        if self.zOffset == 0 and raft.state ~= 2 then
            -- FleetView already applies the saved flip to definition.cells.
            self.construction:draw(
                id,
                c.state,
                c.finish_at,
                raft.position + c.position,
                ocean,
                c.definition.cells,
                scale,
                165
            )
        end
        local cell
        if c.definition.id == 3 and c.dive_finish and c.state == 0 and raft.state == 0 then
            local remaining = math.max(0, c.dive_finish - os.time())
            if remaining > 0 then
                local meterFrame = self.resources:raw("gfx/HUD/dive_game_meter_frame.png")
                local meterFill = self.resources:raw("gfx/HUD/dive_game_meter.png")
                local at = p + Vector2.new(0, -64 * ocean.zoom)
                local fraction = math.clamp(remaining / 8, 0, 1)
                drawCell("diveMeter" .. id, meterFrame, at, ocean.zoom, 104)
                if meterFill then
                    local cropped = self.resources:clipCell(
                        meterFill,
                        0,
                        meterFill.h * (1 - fraction),
                        meterFill.w,
                        meterFill.h * fraction
                    )
                    drawCell(
                        "diveFill" .. id,
                        cropped,
                        at - Vector2.new(meterFill.w * ocean.zoom / 2, meterFill.h * ocean.zoom / 2),
                        ocean.zoom,
                        105,
                        true
                    )
                end
            end
        end
        if self.zOffset == 0 and (c.state == 2 or (c.state == 0 and c.bp < c.definition.bp)) then
            local key = "damage:" .. id
            seenTimers[key] = true
            local badge = self.timers[key]
            if not badge then
                badge = Instance.new("TextLabel")
                badge.Name = "DamageStatus"
                badge.BackgroundTransparency = 0.15
                badge.BackgroundColor3 = Color3.fromRGB(79, 25, 18)
                badge.TextColor3 = Color3.fromRGB(255, 224, 180)
                badge.Font = Enum.Font.GothamBold
                badge.TextSize = 11
                badge.ZIndex = 181
                badge.Parent = self.parent
                self.timers[key] = badge
            end
            badge.Position = UDim2.fromOffset(p.X - 39, p.Y + 5)
            badge.Size = UDim2.fromOffset(78, 15)
            badge.Text = c.state == 2 and "DESTROYED"
                or tostring(c.bp) .. "/" .. tostring(c.definition.bp) .. " BP"
        end
        local asset = c.definition.asset
        if asset and asset:match("%.pvr$") then
            asset = asset:gsub("%.pvr$", ".png")
        end
        if raft.state == 2 then
            covered[id] = true
        elseif c.state == 1 then
            local construction =
                self.resources:cell("xml_resources/rp_menu.xml", "construction_robots")
            if drawCell("construction" .. id, construction, p, scale, 80) then
                covered[id] = true
            end
            seenTimers[id] = true
            local timer = self.timers[id]
            if not timer then
                timer = Instance.new("TextLabel")
                timer.Name = "ConstructionTimer"
                timer.BackgroundTransparency = 1
                timer.TextColor3 = Color3.fromRGB(255, 238, 193)
                timer.TextStrokeTransparency = 0.25
                timer.Font = Enum.Font.GothamBold
                timer.TextSize = 12
                timer.ZIndex = 95 + self.zOffset
                timer.Parent = self.parent
                self.timers[id] = timer
            end
            timer.Position = UDim2.fromOffset(p.X - 95, p.Y - 29)
            timer.Size = UDim2.fromOffset(190, 18)
            timer.Text = NativeGeometry.timeString((c.finish_at or 0) - os.time())
        elseif c.state == 2 then
            local damaged =
                self.resources:cell("xml_resources/texture_busted_raft.xml", "busted_raft_01")
            if drawCell("destroyed" .. id, damaged, p, scale, 80) then
                covered[id] = true
            end
        elseif asset and asset:match("%.bin$") then
            local group = (self.resources.data.animations or {})[asset]
            local comp = NativeGeometry.idleComposition(group)
            local fighter = NativeGeometry.fighter(c.definition.id)
            local staticFallback = fighter and comp == nil
            local phase
            if c.definition.id == 3 and group then
                phase = c.dive_finish and (c.dive_finish <= os.time() and "idle item" or "diving")
                    or "idle"
                comp = group[phase] or comp
            end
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
                    a.raftFighter = fighter
                    a.raftIdle = comp.name
                    a.raftStatic = staticFallback
                    if fighter then
                        a:setMuted(true)
                    end
                    if not staticFallback then
                        a:play(true)
                    end
                    if phase == "diving" and group.drop then
                        a:setAnimation("drop")
                        a.finished = function()
                            a.finished = nil
                            a:setAnimation("diving")
                            a:play(true)
                        end
                        a:play(false)
                    end
                    a.divePhase = phase
                elseif phase and a.divePhase ~= phase then
                    local old = a.divePhase
                    a.divePhase = phase
                    a.finished = nil
                    local transition = phase == "diving" and "drop"
                        or phase == "idle item" and "return"
                        or old == "idle item" and "toss"
                    if transition and group[transition] then
                        a:setAnimation(transition)
                        a.finished = function()
                            a.finished = nil
                            a:setAnimation(phase)
                            a:play(true)
                        end
                        a:play(false)
                    else
                        a:setAnimation(phase)
                        a:play(true)
                    end
                end
                local health = math.clamp((c.bp or 0) / math.max(1, c.definition.bp or 1), 0, 1)
                a.particleFilter = function(layer)
                    return NativeGeometry.particleAllowed(layer.name, health, c.state)
                end
                a.dense = self.dense == true
                a.hflip = c.flipped == 1
                a.tint = health < 1 and Color3.fromRGB(255, 186, 159) or Color3.new(1, 1, 1)
                a.scale = scale
                a.origin = p
                    - Vector2.new(
                        a.comp.width * a.scale / 2,
                        a.comp.height * a.scale / 2 + 24 * a.scale
                    )
                -- Absolute world depth, not the raft-local grid or creation order.
                local backAsset = NativeGeometry.backAnimationPath(asset)
                local backGroup = backAsset and self.resources.data.animations[backAsset]
                local split = backGroup and backGroup.idle and math.floor(span / 2) or 0
                a.z = self.zOffset + depthZ + split
                a.zSpan = math.max(1, span - split)
                a:seek(a.time)
                if c.definition.id == 2 then
                    self.attachments[id] = self.attachments[id]
                        or WeaponArt.create(self.parent, self.resources, 2)
                    WeaponArt.pose(self.attachments[id], a, ocean, p, c.flipped == 1, false)
                end
                if backGroup then
                    local backComp = backGroup and backGroup.idle
                    if backComp then
                        seenBack[id] = true
                        local back = self.backAnimations[id]
                        if not back then
                            back =
                                Hydra.AEAnim.new(self.parent, self.resources, backComp, backGroup)
                            self.backAnimations[id] = back
                            if fighter then
                                back:setMuted(true)
                            end
                        end
                        local target = backGroup[a.comp.name] and a.comp.name or "idle"
                        if back.comp.name ~= target then
                            back:setAnimation(target)
                            if fighter then
                                back:setMuted(not (a.raftAttacking and target == a.comp.name))
                            end
                        end
                        back.dense = a.dense
                        back.hflip = a.hflip
                        back.tint = a.tint
                        back.scale = a.scale
                        back.origin = p
                            - Vector2.new(
                                back.comp.width * back.scale / 2,
                                back.comp.height * back.scale / 2 + 24 * back.scale
                            )
                        back.z = self.zOffset + depthZ
                        back.zSpan = math.max(1, split)
                        back.particleFilter = a.particleFilter
                        -- Drive both complementary pieces from one animation clock.
                        back:seek(a.time)
                        if not back.playing and a.playing then
                            back:play(a.loop)
                        end
                    end
                end
                for _, sprite in a.sprites do
                    if sprite.gui.Visible then
                        covered[id] = true
                        break
                    end
                end
            end
        elseif asset then
            cell = self.resources:raw(asset)
            if cell and cell.w > 0 and drawCell("part" .. id, cell, p, scale, depthZ) then
                local sprite = self.sprites["part" .. id]
                if c.flipped == 1 and sprite then
                    sprite:pose(
                        p.X + (cell.ow or cell.w) * scale / 2,
                        p.Y - (cell.oh or cell.h) * scale / 2,
                        -scale,
                        scale,
                        0,
                        1,
                        sprite.gui.ZIndex
                    )
                end
                covered[id] = true
            end
        end
    end
    if self.zOffset == 0 and (raft.state == 2 or (raft.state == 0 and raft.bp < raft.maxBP)) then
        local key = "raftDamage"
        seenTimers[key] = true
        local badge = self.timers[key]
        if not badge then
            badge = Instance.new("TextLabel")
            badge.Name = "RaftDamageStatus"
            badge.BackgroundTransparency = 0.1
            badge.BackgroundColor3 = Color3.fromRGB(79, 25, 18)
            badge.TextColor3 = Color3.fromRGB(255, 224, 180)
            badge.Font = Enum.Font.GothamBold
            badge.TextSize = 11
            badge.ZIndex = 181
            badge.Parent = self.parent
            self.timers[key] = badge
        end
        badge.Position = UDim2.fromOffset(center.X - 50, center.Y + 18 * ocean.zoom)
        badge.Size = UDim2.fromOffset(100, 15)
        badge.Text = raft.state == 2 and "RAFT DESTROYED"
            or "RAFT " .. raft.bp .. "/" .. raft.maxBP .. " BP"
    end
    if self.zOffset == 0 then
        self.construction:draw(
            "raft",
            raft.state,
            raft.finish_at,
            raft.position,
            ocean,
            RAFT_CELLS,
            scale,
            165
        )
    end
    if raft.state == 1 then
        local id = "raft"
        seenTimers[id] = true
        local timer = self.timers[id]
        if not timer then
            timer = Instance.new("TextLabel")
            timer.Name = "RaftConstructionTimer"
            timer.BackgroundTransparency = 1
            timer.TextColor3 = Color3.new(1, 1, 1)
            timer.TextStrokeTransparency = 0.2
            timer.TextSize = 13
            timer.ZIndex = 105 + self.zOffset
            timer.Parent = self.parent
            self.timers[id] = timer
        end
        timer.Position = UDim2.fromOffset(center.X - 95, center.Y - 22)
        timer.Size = UDim2.fromOffset(190, 20)
        local remaining = math.max(0, (raft.finish_at or 0) - os.time())
        timer.Text = NativeGeometry.timeString(remaining)
    end
    for id, timer in self.timers do
        if not seenTimers[id] then
            timer:Destroy()
            self.timers[id] = nil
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
    for id, a in self.backAnimations do
        if not seenBack[id] then
            a:destroy()
            self.backAnimations[id] = nil
        end
    end
    for id, parts in self.attachments do
        if not seenAnimations[id] then
            WeaponArt.destroy(parts)
            self.attachments[id] = nil
        end
    end
    self.construction:finish()
    return visible, covered
end

function RaftRenderer:pickComponent(screenPoint)
    local selected, priority
    for id, parts in self.attachments do
        for _, anim in parts do
            for _, sprite in anim.sprites do
                if
                    sprite:hitTest(screenPoint) and (not priority or sprite.gui.ZIndex > priority)
                then
                    selected, priority = id, sprite.gui.ZIndex
                end
            end
        end
    end
    for id, anim in self.backAnimations do
        for _, sprite in anim.sprites do
            if sprite:hitTest(screenPoint) and (not priority or sprite.gui.ZIndex > priority) then
                selected, priority = id, sprite.gui.ZIndex
            end
        end
    end
    for id, anim in self.animations do
        -- The native animation pick API only considers pick-enabled layers.
        -- Ordinary weapons often have no pick ID. Test their visible art too.
        for _, sprite in anim.sprites do
            if sprite:hitTest(screenPoint) then
                local z = sprite.gui.ZIndex
                if not priority or z > priority then
                    selected, priority = id, z
                end
            end
        end
    end
    for key, sprite in self.sprites do
        local id = tonumber(
            key:match("^part(%d+)$")
                or key:match("^construction(%d+)$")
                or key:match("^destroyed(%d+)$")
        )
        if id and sprite:hitTest(screenPoint) then
            local z = sprite.gui.ZIndex
            if not priority or z > priority then
                selected, priority = id, z
            end
        end
    end
    return selected, priority
end

function RaftRenderer:playAttack(componentId)
    if self.zOffset == 0 then
        return
    end
    for id, animation in self.animations do
        if not animation.raftFighter then
            continue
        end
        if componentId ~= nil and id ~= componentId then
            continue
        end
        local group = animation.group
        local names = {}
        for name in group or {} do
            local normalized = string.lower(name)
            if
                normalized == "attack"
                or normalized == "fire"
                or normalized == "shoot"
                or normalized == "attack_front"
                or normalized == "fire_front"
            then
                table.insert(names, name)
            end
        end
        table.sort(names)
        local selected = names[1]
        if selected then
            local idle = animation.raftIdle or animation.comp.name
            animation.raftAttacking = true
            animation:setAnimation(selected)
            animation:setMuted(false)
            local back = self.backAnimations[id]
            if back and back:hasAnimation(selected) then
                back:setAnimation(selected)
                back:setMuted(false)
                back:play(false)
            end
            animation.finished = function()
                animation.finished = nil
                animation.raftAttacking = false
                animation:setMuted(true)
                if back and not back.destroyed then
                    back:setMuted(true)
                end
                if animation:hasAnimation(idle) then
                    animation:setAnimation(idle)
                    if not animation.raftStatic then
                        animation:play(true)
                    end
                    if back and not back.destroyed and back:hasAnimation(idle) then
                        back:setAnimation(idle)
                        back:play(true)
                    end
                end
            end
            animation:play(false)
            WeaponArt.attack(self.attachments[id] or {})
        end
    end
end

function RaftRenderer:destroy()
    self.construction:destroy()
    for _, parts in self.attachments do
        WeaponArt.destroy(parts)
    end
    table.clear(self.attachments)
    for _, timer in self.timers do
        timer:Destroy()
    end
    table.clear(self.timers)
    for _, a in pairs(self.animations) do
        a:destroy()
    end
    for _, s in pairs(self.sprites) do
        s:destroy()
    end
    for _, a in self.backAnimations do
        a:destroy()
    end
    table.clear(self.backAnimations)
    table.clear(self.animations)
    table.clear(self.sprites)
end
return RaftRenderer
