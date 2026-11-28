-- Supports both baked frames and compact Rev1.5 property tracks.
local Pose = require(script.Parent.CompositionPose)
local ParticleSystem = require(script.Parent.ParticleSystem)
local SoundEngine = require(script.Parent.SoundEngine)
local Sprite = require(script.Parent.Sprite)
local Scheduler = require(script.Parent.FrameScheduler)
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
        z = 1,
    }, AEAnim)
    self.parentConnection = parent.Destroying:Connect(function()
        self:destroy()
    end)
    self:seek(0)
    return self
end

function AEAnim:seek(t, dt)
    if self.destroyed then
        return
    end
    local c = self.comp
    self.time = math.clamp(t, 0, c.duration)
    local frame, effects
    if c.layers then
        frame, effects = Pose.draws(c, self.group, self.time)
    else
        local index = self.time >= c.duration and #c.frames
            or math.clamp(math.floor(self.time * c.fps + 1e-5) + 1, 1, #c.frames)
        frame = c.frames[index]
    end
    local textSeen = {}
    for i, d in ipairs(frame) do
        local sprite = self.sprites[i]
        if not sprite then
            sprite = Sprite.new(self.parent, self.resources)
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
                override.width or math.max(1, d.cropW), override.height or math.max(1, d.cropH)
            local cx, cy = width / 2, height / 2
            label.Position = UDim2.fromOffset(
                self.origin.X + (d.tx + d.a * cx + d.c * cy) * self.scale,
                self.origin.Y + (d.ty + d.b * cx + d.d * cy) * self.scale
            )
            label.Size = UDim2.fromOffset(width * sx * self.scale, height * sy * self.scale)
            label.Rotation = math.deg(math.atan2(d.b, d.a))
            label.Text = override.text
            label.TextScaled = true
            label.TextColor3 = override.color or Color3.new(1, 1, 1)
            label.TextTransparency = 1 - math.clamp(d.opacity / 100, 0, 1)
            label.ZIndex = self.z + i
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
        local path = remap and remap.path or d.path
        local name = remap and remap.sprite or d.sprite
        if name and name ~= "" then
            cell = self.resources:cell(path, name)
        else
            cell = self.resources:raw(path, { x = d.cropX, y = d.cropY, w = d.cropW, h = d.cropH })
        end
        if sprite:setCell(cell) then
            local sx = math.sqrt(d.a * d.a + d.b * d.b)
            local sy = sx > 1e-8 and (d.a * d.d - d.b * d.c) / sx or 0
            local angle = math.deg(math.atan2(d.b, d.a))
            sprite:pose(
                self.origin.X + d.tx * self.scale,
                self.origin.Y + d.ty * self.scale,
                sx * self.scale,
                sy * self.scale,
                angle,
                self.visible and d.opacity / 100 or 0,
                self.z + i,
                Color3.fromRGB(d.r or 255, d.g or 255, d.blue or 255)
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
        local active = self.visible
            and e.time >= l.start
            and (l.endTime <= l.start or e.time < l.endTime)
        if state.lastTime and e.time < state.lastTime then
            state.active = false
            if state.voice then
                self.sound:stop(state.voice)
                state.voice = nil
            end
            if state.particle then
                state.particle:stop(true)
            end
        end
        state.lastTime = e.time
        if l.type == 4 then
            local crossed = state.lastTimeBefore
                and state.lastTimeBefore < l.start
                and e.time >= l.start
            if (active or crossed) and not state.active and not self.muted and self.visible then
                state.voice = self.sound:play(l.path)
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
                local pos = self.origin + Vector2.new(e.matrix[5], e.matrix[6]) * self.scale
                if active and not state.active then
                    state.particle:fireAt(pos)
                elseif not active and state.active then
                    state.particle:stop(false)
                end
                state.particle.scale = self.scale
                state.particle.z = self.z
                state.particle:setVisible(self.visible)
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
    self.connection = Scheduler.connect(function(dt)
        local t = self.time + dt * self.speed
        local duration = self.comp.duration
        if t >= duration then
            if self.loop and duration > 0 then
                local marker = math.clamp(self.comp.marker or 0, 0, duration)
                t = marker < duration and marker + (t - duration) % (duration - marker) or duration
            else
                self:seek(duration, dt)
                self:pause()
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
                if self.finished then
                    self.finished(self.comp.name)
                end
                if not self.destroyed and #self.queue > 0 then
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
    local comp = assert(self.group and self.group[name], "Unknown composition: " .. tostring(name))
    self:clearEffects()
    self.comp = comp
    self:seek(0)
end

function AEAnim:hasAnimation(name)
    return self.group and self.group[name] ~= nil or false
end

function AEAnim:queueAnimation(name)
    assert(self:hasAnimation(name), "Unknown composition")
    table.insert(self.queue, name)
end

function AEAnim:AddRemap(layer, path, sprite)
    self.remaps[layer] = { path = path, sprite = sprite }
    self:seek(self.time)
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
