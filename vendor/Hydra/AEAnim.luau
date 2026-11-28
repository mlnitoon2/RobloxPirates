-- Supports both baked frames and compact Rev1.5 property tracks.
local Pose = require(script.Parent.CompositionPose)
local EffectClock = require(script.Parent.EffectClock)
local ParticleSystem = require(script.Parent.ParticleSystem)
local SoundEngine = require(script.Parent.SoundEngine)
local Sprite = require(script.Parent.Sprite)
local Scheduler = require(script.Parent.FrameScheduler)
-- Dense fleets share immutable sampled idle poses. Attack and UI
-- animations retain their full temporal resolution.
local idleCache = setmetatable({}, { __mode = "k" })

local function sampledPose(comp, group, time)
    local sample = math.floor(time * 15 + 0.00001)
    if sample > 450 or time >= comp.duration then
        return Pose.draws(comp, group, time)
    end
    local cache = idleCache[comp]
    if not cache then
        cache = {}
        idleCache[comp] = cache
    end
    local frame = cache[sample]
    if not frame then
        local draws, effects = Pose.draws(comp, group, sample / 15)
        frame = { draws, effects }
        cache[sample] = frame
    end
    return frame[1], frame[2]
end

local function isIdle(anim)
    return anim.dense
        and anim.loop
        and string.find(string.lower(anim.comp.name or ""), "idle", 1, true) ~= nil
end
local AEAnim = {}
AEAnim.__index = AEAnim

function AEAnim.new(parent, resources, composition, group)
    assert(
        composition.layers or (composition.frames and #composition.frames > 0),
        "empty animation"
    )
    local self = setmetatable({
        parent = parent,
        resources = resources,
        comp = composition,
        group = group,
        sprites = {},
        queue = {},
        remaps = {},
        effects = {},
        text = {},
        textLabels = {},
        sound = SoundEngine.new(resources),
        visible = true,
        time = 0,
        speed = 1,
        playing = false,
        loop = false,
        origin = Vector2.zero,
        scale = 1,
        rotation = 0,
        hflip = false,
        vflip = false,
        tint = Color3.new(1, 1, 1),
        alpha = 1,
        pickID = 0,
        z = 1,
    }, AEAnim)
    self.parentConnection = parent.Destroying:Connect(function()
        self:destroy()
    end)
    self:seek(0)
    return self
end

function AEAnim:outerMatrix()
    local xScale = self.scale * (self.hflip and -1 or 1)
    local yScale = self.scale * (self.vflip and -1 or 1)
    local cosine, sine = math.cos(math.rad(self.rotation)), math.sin(math.rad(self.rotation))
    local xOffset = self.hflip and (self.comp.width or 0) * self.scale or 0
    local yOffset = self.vflip and (self.comp.height or 0) * self.scale or 0
    return {
        cosine * xScale,
        sine * xScale,
        -sine * yScale,
        cosine * yScale,
        self.origin.X + cosine * xOffset - sine * yOffset,
        self.origin.Y + sine * xOffset + cosine * yOffset,
    }
end

function AEAnim:seek(t, dt)
    if self.destroyed then
        return
    end
    local previousOrigin, previousScale = self.particleOrigin, self.particleScale
    if
        previousOrigin
        and previousScale
        and previousScale > 0
        and (previousOrigin ~= self.origin or previousScale ~= self.scale)
    then
        local ratio = self.scale / previousScale
        for _, state in self.effects do
            if state.particle then
                state.particle:rebase(previousOrigin, self.origin, ratio)
            end
        end
    end
    self.particleOrigin, self.particleScale = self.origin, self.scale
    local c = self.comp
    self.time = math.clamp(t, 0, c.duration)
    local frame, effects
    if c.layers then
        if isIdle(self) then
            frame, effects = sampledPose(c, self.group, self.time)
        else
            frame, effects = Pose.draws(c, self.group, self.time)
        end
    else
        local index = self.time >= c.duration and #c.frames
            or math.clamp(math.floor(self.time * c.fps + 1e-5) + 1, 1, #c.frames)
        frame = c.frames[index]
    end
    local outer = self:outerMatrix()
    local textSeen = {}
    self.pickLayers = {}
    for i, source in ipairs(frame) do
        local priority = self.z
            + (
                self.zSpan
                    and math.floor((i - 1) * math.max(1, self.zSpan) / math.max(1, #frame))
                or i
            )
        local d = table.clone(source)
        local m = Pose.multiply(outer, { d.a, d.b, d.c, d.d, d.tx, d.ty })
        d.a, d.b, d.c, d.d, d.tx, d.ty = table.unpack(m)
        local sprite = self.sprites[i]
        if not sprite then
            sprite = Sprite.new(self.parent, self.resources)
            sprite.animationSprite = true
            self.sprites[i] = sprite
        end
        local override = self.text[d.name]
        if override then
            sprite.gui.Visible = false
            local label = self.textLabels[i]
            if not label then
                label = Instance.new("TextLabel")
                label.BackgroundTransparency = 1
                label.AnchorPoint = Vector2.new(0.5, 0.5)
                label.Parent = self.parent
                self.textLabels[i] = label
            end
            local sx = math.sqrt(d.a * d.a + d.b * d.b)
            local sy = math.sqrt(d.c * d.c + d.d * d.d)
            local width, height =
                override.width or math.max(1, d.cropW or 1),
                override.height or math.max(1, d.cropH or 1)
            local cx, cy = width / 2, height / 2
            label.Position =
                UDim2.fromOffset(d.tx + d.a * cx + d.c * cy, d.ty + d.b * cx + d.d * cy)
            label.Size = UDim2.fromOffset(width * sx, height * sy)
            label.Rotation = math.deg(math.atan2(d.b, d.a))
            label.Text = override.text
            label.TextScaled = true
            label.TextColor3 = override.color or Color3.new(1, 1, 1)
            label.TextTransparency = 1 - math.clamp(d.opacity / 100 * self.alpha, 0, 1)
            label.ZIndex = priority
            label.Visible = self.visible
            textSeen[i] = true
            continue
        end
        if d.path == "" then
            sprite.gui.Visible = false
            continue
        end
        local cell
        local remap = self.remaps[d.name]
        local path = remap and remap.path ~= "" and remap.path or d.path
        local name = remap and remap.sprite ~= "" and remap.sprite or d.sprite
        if name and name ~= "" then
            cell = self.resources:cell(path, name)
        else
            cell = self.resources:raw(path, { x = d.cropX, y = d.cropY, w = d.cropW, h = d.cropH })
        end
        if sprite:setCell(cell) then
            sprite:SetPickID(self.pickID)
            self.pickLayers[i] = d.name
            local sx = math.sqrt(d.a * d.a + d.b * d.b)
            local sy = sx > 1e-8 and (d.a * d.d - d.b * d.c) / sx or 0
            local angle = math.deg(math.atan2(d.b, d.a))
            sprite:pose(
                d.tx,
                d.ty,
                sx,
                sy,
                angle,
                self.visible and d.opacity / 100 * self.alpha or 0,
                priority,
                Color3.new(
                    (d.r or 255) / 255 * self.tint.R,
                    (d.g or 255) / 255 * self.tint.G,
                    (d.blue or 255) / 255 * self.tint.B
                )
            )
        end
    end
    for i = #frame + 1, #self.sprites do
        self.sprites[i].gui.Visible = false
    end
    for i, label in pairs(self.textLabels) do
        if not textSeen[i] then
            label.Visible = false
        end
    end
    if dt then
        self:updateEffects(effects or {}, dt)
    end
end

function AEAnim:updateEffects(effects, dt)
    local seen = {}
    for _, e in ipairs(effects) do
        local l = e.layer
        local key = e.key
        seen[key] = true
        local state = self.effects[key] or {}
        self.effects[key] = state
        if l.type ~= 4 and self.particleFilter and not self.particleFilter(l) then
            if state.particle then
                state.particle:destroy()
                state.particle = nil
            end
            state.active, state.fired = false, false
            continue
        end
        local startTime, endTime = l.start or 0, l.endTime or -1
        local active =
            EffectClock.particle(e.time, startTime, endTime, self.visible and e.opacity > 0)
        local wrapped = state.lastTime and e.time < state.lastTime
        if wrapped then
            state.fired = false
            -- A timeline loop is not a particle reset. Continuous emitters
            -- keep emitting; finite emitters can retrigger without clearing tails.
            if state.particle and state.particle.info.lifetime ~= -1 then
                state.active = false
            end
        end
        state.lastTime = e.time
        if l.type == 4 then
            if
                EffectClock.sound(state, e.time, startTime, endTime, self.muted or not self.visible)
            then
                local path = l.path
                if type(path) == "string" and not path:find("/", 1, true) then
                    path = "audio/sfx/" .. path
                end
                if type(path) == "string" then
                    state.voice = self.sound:play(path)
                end
            end
        else
            if not state.particle then
                local info = (self.resources.data.particles or {})[l.name]
                if not info then
                    info = (self.resources.data.particles or {})["particles/" .. l.name]
                end
                if info then
                    state.particle = ParticleSystem.new(self.parent, self.resources, info, l.path)
                    state.particle.scale = self.scale
                    state.particle.z = self.z
                end
            end
            if state.particle then
                local matrix = Pose.multiply(self:outerMatrix(), e.matrix)
                local pos = Vector2.new(matrix[5], matrix[6])
                if active and not state.active then
                    state.particle:fireAt(pos)
                elseif not active and state.active then
                    state.particle:stop(false)
                end
                state.particle.scale = self.scale
                state.particle.z = self.z
                state.particle:setVisible(self.visible)
                state.particle.color = self.tint
                if active then
                    state.particle.alpha = self.alpha * e.opacity / 100
                end
                state.particle:setPosition(pos, false)
                state.particle:tick(dt)
            end
        end
        state.active = active
        state.lastTimeBefore = e.time
    end
    for key, state in pairs(self.effects) do
        if not seen[key] then
            state.active = false
            state.fired = false
            if state.particle then
                state.particle:stop(false)
                state.particle:tick(dt)
            end
        end
    end
end

function AEAnim:clearEffects()
    if self.tail then
        self.tail:Disconnect()
        self.tail = nil
    end
    for _, state in pairs(self.effects) do
        if state.voice then
            self.sound:stop(state.voice)
        end
        if state.particle then
            state.particle:destroy()
        end
    end
    table.clear(self.effects)
    self.sound:stopAll()
end

function AEAnim:play(loop)
    if self.destroyed then
        return
    end
    if self.tail then
        self.tail:Disconnect()
        self.tail = nil
    end
    self.loop = loop == nil and (self.comp.marker or -1) >= 0 or loop == true
    if self.time >= self.comp.duration then
        self:clearEffects()
        self:seek(0)
    end
    self.sound:setPaused(false)
    if self.connection then
        self.connection:Disconnect()
    end
    self.playing = true
    local accumulated = 0
    self.connection = Scheduler.connect(function(dt)
        if isIdle(self) and self.comp.duration > 0.2 then
            accumulated += dt
            if accumulated < 1 / 15 then
                return
            end
            dt = accumulated
            accumulated = 0
        elseif accumulated > 0 then
            dt += accumulated
            accumulated = 0
        end
        local t = self.time + dt * self.speed
        local duration = self.comp.duration
        if t >= duration then
            if self.loop and duration > 0 then
                t = Pose.loopTime(t, duration, self.comp.marker)
                local comp, connection = self.comp, self.connection
                if self.finished then
                    self.finished(comp.name)
                end
                if self.destroyed or self.comp ~= comp or self.connection ~= connection then
                    return
                end
            else
                self:seek(duration, dt)
                self:pause()
                -- Completed animations must not truncate already-fired one-shots.
                self.sound:setPaused(false)
                for _, state in pairs(self.effects) do
                    if state.particle then
                        state.particle:stop(false)
                    end
                end
                self.tail = Scheduler.connect(function(delta)
                    local alive = false
                    for _, state in pairs(self.effects) do
                        if state.particle then
                            state.particle:tick(delta)
                            if #state.particle.particles > 0 then
                                alive = true
                            end
                        end
                    end
                    if not alive and self.tail then
                        self.tail:Disconnect()
                        self.tail = nil
                    end
                end)
                local comp = self.comp
                if self.finished then
                    self.finished(comp.name)
                end
                if
                    not self.destroyed
                    and self.comp == comp
                    and not self.playing
                    and #self.queue > 0
                then
                    self:setAnimation(table.remove(self.queue, 1))
                    self:play()
                end
                return
            end
        end
        self:seek(t, dt)
    end)
end

function AEAnim:setAnimation(name)
    local comp =
        assert(Pose.findComposition(self.group, name), "Unknown composition: " .. tostring(name))
    self:clearEffects()
    self.comp = comp
    if self.clearValues then
        table.clear(self.text)
        table.clear(self.remaps)
    end
    self:seek(0)
end

function AEAnim:setClearValues(enabled)
    self.clearValues = enabled == true
end

function AEAnim:GetPriorityRange()
    local low, high = math.huge, -math.huge
    for _, layer in self.comp.layers or {} do
        low = math.min(low, layer.order)
        high = math.max(high, layer.order)
    end
    if low == math.huge then
        return 0, 0
    end
    return low, high
end

function AEAnim:centered()
    return self.comp.flag == true or self.comp.flag == 1
end

function AEAnim:hasAnimation(name)
    return Pose.findComposition(self.group, name) ~= nil
end

function AEAnim:animationID()
    return self.comp.index or -1
end

function AEAnim:queueAnimation(name)
    assert(self:hasAnimation(name), "Unknown composition")
    table.insert(self.queue, name)
end

function AEAnim:AddRemap(layer, path, sprite)
    self.remaps[layer] = { path = path, sprite = sprite }
    self:seek(self.time)
end

function AEAnim:getLayerTransform(name)
    if not self.comp.layers then
        return nil
    end
    local poses = Pose.resolve(self.comp, self.time, self:outerMatrix(), 100 * self.alpha)
    for index, layer in ipairs(self.comp.layers) do
        if layer.name == name and poses[index].valid then
            return poses[index].matrix
        end
    end
end

function AEAnim:getLayerPosition(name)
    local pose = self:getLayerPose(name)
    if pose then
        return Vector2.new(pose.x, pose.y)
    end
end

function AEAnim:getLayerScale(name)
    local pose = self:getLayerPose(name)
    if pose then
        return Vector2.new(pose.scaleX, pose.scaleY)
    end
end

function AEAnim:getLayerRotation(name)
    local pose = self:getLayerPose(name)
    return pose and pose.rotation or 0
end

function AEAnim:getLayerOpacity(name)
    local pose = self:getLayerPose(name)
    return pose and pose.opacity or 0
end

function AEAnim:duration()
    return self.comp.duration
end

function AEAnim:width()
    return self.comp.width or 0
end

function AEAnim:height()
    return self.comp.height or 0
end

function AEAnim:setTime(value)
    assert(
        type(value) == "number" and value == value and math.abs(value) < math.huge,
        "Invalid animation time"
    )
    self:clearEffects()
    self:seek(value)
    -- A seek updates rendering without replaying elapsed audio or spawning old particles.
    local _, effects = Pose.draws(self.comp, self.group, self.time)
    for _, effect in effects do
        if effect.layer.type == 4 then
            self.effects[effect.key] =
                EffectClock.seek(effect.time, effect.layer.start or 0, effect.layer.endTime or -1)
        end
    end
end

function AEAnim:getLayerSize(name)
    if not self.comp.layers then
        return nil
    end
    for _, layer in self.comp.layers do
        if layer.name == name then
            local child = layer.child and self.group and self.group[layer.child]
            if child then
                return Vector2.new(child.width, child.height)
            end
            local pose = Pose.evaluate(layer, self.time)
            if pose.cropW > 0 and pose.cropH > 0 then
                return Vector2.new(pose.cropW, pose.cropH)
            end
            local remap = self.remaps[name]
            local path = remap and remap.path and remap.path ~= "" and remap.path or layer.path
            local spriteName = remap and remap.sprite and remap.sprite ~= "" and remap.sprite
                or pose.sprite
            local cell = path
                and (
                    spriteName ~= "" and self.resources:cell(path, spriteName)
                    or self.resources:raw(path)
                )
            if cell then
                return Vector2.new(cell.ow or cell.w, cell.oh or cell.h)
            end
        end
    end
end

function AEAnim:SetRotation(rotation)
    self.rotation = rotation
    self:seek(self.time)
end

function AEAnim:SetPriority(priority)
    self.z = priority
    self:seek(self.time)
end

function AEAnim:setHFlip(value)
    self.hflip = value == true
    self:seek(self.time)
end

function AEAnim:setVFlip(value)
    self.vflip = value == true
    self:seek(self.time)
end

function AEAnim:SetColorProper(r, g, b, a)
    self.tint = Color3.fromRGB(r, g, b)
    self.alpha = math.clamp(a / 255, 0, 1)
    self:seek(self.time)
end

function AEAnim:SetPickID(id)
    self.pickID = id
end

function AEAnim:GetPickID()
    return self.pickID
end

function AEAnim:pick(point)
    if not self.visible or self.destroyed then
        return nil
    end
    for index = #self.sprites, 1, -1 do
        local sprite = self.sprites[index]
        if self.pickLayers and self.pickLayers[index] and sprite:hitTest(point) then
            return self.pickID, self.pickLayers[index]
        end
    end
end

function AEAnim:getLayerPose(name)
    for _, layer in ipairs(self.comp.layers or {}) do
        if layer.name == name then
            return Pose.evaluate(layer, self.time)
        end
    end
end

function AEAnim:setText(layer, text, color, width, height)
    if not self:getLayerPose(layer) then
        return false
    end
    self.text[layer] = text ~= nil
            and { text = tostring(text), color = color, width = width, height = height }
        or nil
    self:seek(self.time)
    return true
end

function AEAnim:SetVisible(value)
    self.visible = value == true
    for _, state in self.effects do
        if state.particle then
            state.particle:setVisible(self.visible)
        end
    end
    self:seek(self.time)
end

function AEAnim:setMuted(value)
    self.muted = value == true
    self.sound:setMuted(self.muted)
end

function AEAnim:pause()
    self.playing = false
    self.sound:setPaused(true)
    if self.connection then
        self.connection:Disconnect()
        self.connection = nil
    end
end

function AEAnim:destroy()
    if self.destroyed then
        return
    end
    self.destroyed = true
    if self.parentConnection then
        self.parentConnection:Disconnect()
        self.parentConnection = nil
    end
    self:pause()
    self:clearEffects()
    self.sound:destroy()
    for _, s in ipairs(self.sprites) do
        s:destroy()
    end
    table.clear(self.sprites)
    for _, label in pairs(self.textLabels) do
        label:Destroy()
    end
    table.clear(self.textLabels)
end
return AEAnim
