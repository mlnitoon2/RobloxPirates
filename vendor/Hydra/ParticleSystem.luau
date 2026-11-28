-- GUI particle simulator based on HydraLegacy PSI parameters.
local Sprite = require(script.Parent.Sprite)
local ParticleRNG = require(script.Parent.ParticleRNG)
local ParticleSystem = {}
ParticleSystem.__index = ParticleSystem

function ParticleSystem.new(parent, resources, info, texture, seed, limit)
    local cell = resources:raw(texture)
    if not cell or cell.w <= 0 or cell.h <= 0 then
        local name = info.textureName
        if name then
            cell = resources:raw("gfx/fx/" .. name)
        end
    end
    return setmetatable({
        parent = parent,
        resources = resources,
        info = info,
        cell = cell,
        rng = ParticleRNG.new(seed or Random.new():NextInteger(0, 2147483647)),
        limit = limit or 4096,
        particles = {},
        spritePool = {},
        position = Vector2.zero,
        previous = Vector2.zero,
        age = -2,
        residue = 0,
        ticks = 0,
        lifetimeScale = 1,
        accumulator = 0,
        visible = true,
        color = Color3.new(1, 1, 1),
        alpha = 1,
        scale = 1,
        z = 100,
        pathMode = -1,
        pathPlaying = false,
        pickable = true,
        autoDelete = false,
    }, ParticleSystem)
end

function ParticleSystem:fire()
    self.age = self.info.lifetime == -1 and -1 or 0
    self.ticks = 0
end

function ParticleSystem:fireAt(p)
    self:stop(false)
    self:setPosition(p, false)
    self:fire()
end

function ParticleSystem:stop(clear)
    self.age = -2
    if clear then
        for _, p in ipairs(self.particles) do
            p.sprite.gui.Visible = false
            table.insert(self.spritePool, p.sprite)
        end
        table.clear(self.particles)
    end
end

function ParticleSystem:setPosition(p, move)
    local delta = p - self.position
    if move then
        for _, q in ipairs(self.particles) do
            q.position += delta
            q.origin += delta
        end
        self.previous += delta
    else
        self.previous = self.age ~= -2 and self.position or p
    end
    self.position = p
end

-- Existing particles are expressed in screen coordinates. Reproject them
-- when the owning composition pans or zooms, not when the emitter animates.

function ParticleSystem:rebase(oldOrigin, newOrigin, ratio)
    local function transform(p)
        return newOrigin + (p - oldOrigin) * ratio
    end
    self.position = transform(self.position)
    self.previous = transform(self.previous)
    self.scale *= ratio
    for _, p in self.particles do
        p.position = transform(p.position)
        p.origin = transform(p.origin)
        self:drawParticle(p)
    end
end

function ParticleSystem:spawn()
    local i, r = self.info, self.rng
    local function random(a, b)
        return a + (b - a) * (r:next() / 4294967296)
    end
    local function range(a)
        return random(a[1], a[2])
    end
    local function vary(a, b, v)
        return a + (b - a) * v * (r:next() / 4294967296)
    end
    local lifetime = range(i.particleLife)
    if lifetime <= 0 then
        return
    end
    local pos = self.previous:Lerp(self.position, random(0, 1))
        + Vector2.new(random(-2, 2), random(-2, 2)) * self.scale
    random(-2, 2)
    local angle = i.direction - math.pi / 2 + random(-i.spread / 2, i.spread / 2)
    if i.relative and self.position ~= self.previous then
        local d = self.previous - self.position
        angle += math.atan2(d.Y, d.X) + math.pi / 2
    end
    local velocity = Vector2.new(math.cos(angle), math.sin(angle)) * range(i.speed)
    local gravity, radial, tangential = range(i.gravity), range(i.radial), range(i.tangential)
    local size = vary(i.sizeStart, i.sizeEnd, i.sizeVariation)
    local spin = vary(i.spinStart, i.spinEnd, i.spinVariation)
    local color = {}
    for n = 1, 4 do
        color[n] =
            vary(i.colorStart[n], i.colorEnd[n], n == 4 and i.alphaVariation or i.colorVariation)
    end
    local sprite = table.remove(self.spritePool) or Sprite.new(self.parent, self.resources)
    sprite:setCell(self.cell)
    sprite:SetPickID(self.pickable and 0 or 0xff000000)
    local particle = {
        sprite = sprite,
        position = pos,
        origin = pos,
        velocity = velocity,
        gravity = gravity,
        radial = radial,
        tangential = tangential,
        size = size,
        spin = spin,
        color = color,
        lifetime = lifetime,
        age = 0,
    }
    table.insert(self.particles, particle)
    self:drawParticle(particle)
end

function ParticleSystem:setRandomSource(rng)
    assert(rng and type(rng.next) == "function", "Missing RNG")
    self.rng = rng
end

function ParticleSystem:setParticleScale(scale)
    assert(scale >= 0 and scale < math.huge, "Invalid scale")
    self.scale = scale
end

function ParticleSystem:setPickable(pickable)
    self.pickable = pickable == true
    for _, particle in self.particles do
        particle.sprite:SetPickID(self.pickable and 0 or 0xff000000)
    end
end

function ParticleSystem:setColor(r, g, b, a)
    self.color = Color3.fromRGB(r, g, b)
    self.alpha = math.clamp(a / 255, 0, 1)
end

function ParticleSystem:setPartSpriteMask(left, top, right, bottom)
    self.mask = left >= 0 and { left, top, right, bottom } or nil
    for _, particle in self.particles do
        self:drawParticle(particle)
    end
end

function ParticleSystem:setAutoDelete(enabled)
    self.autoDelete = enabled == true
end

function ParticleSystem:emitterAge()
    return self.age
end

function ParticleSystem:emitting()
    return self.age ~= -2
end

function ParticleSystem:setLifetimeScale(scale)
    assert(scale > 0 and scale < math.huge, "Invalid lifetime scale")
    self.lifetimeScale = scale
end

function ParticleSystem:setVisible(visible)
    if self.visible == visible then
        return
    end
    self.visible = visible
    for _, particle in self.particles do
        self:drawParticle(particle)
    end
end

function ParticleSystem:drawParticle(p)
    if not self.cell or not self.visible then
        p.sprite.gui.Visible = false
        return
    end
    local cell = self.cell
    if self.mask then
        local m = self.mask
        cell = self.resources:clipCell(cell, m[1], m[2], m[3] - m[1], m[4] - m[2])
    end
    if p.sprite.cell ~= cell then
        p.sprite:setCell(cell)
    end
    if not cell then
        return
    end
    local i = self.info
    local u = math.clamp(p.age / (p.lifetime * self.lifetimeScale), 0, 1)
    local size = (p.size + (i.sizeEnd - p.size) * u) * self.scale
    if size <= 0 or size ~= size then
        p.sprite.gui.Visible = false
        return
    end
    local spin = p.spin + (i.spinEnd - p.spin) * u
    local color = {}
    for k = 1, 4 do
        color[k] = math.clamp(p.color[k] + (i.colorEnd[k] - p.color[k]) * u, 0, 1)
    end
    local dx = (self.cell.ow or self.cell.w) * size / 2
    local dy = (self.cell.oh or self.cell.h) * size / 2
    local cosine, sine = math.cos(spin), math.sin(spin)
    p.sprite:pose(
        p.position.X - dx * cosine + dy * sine,
        p.position.Y - dx * sine - dy * cosine,
        size,
        size,
        math.deg(spin),
        color[4] * self.alpha,
        self.z,
        Color3.new(color[1] * self.color.R, color[2] * self.color.G, color[3] * self.color.B)
    )
end

-- Native ParticleSystem::play/updatePlay. Shipped PSI files have no
-- path points, but retain the API for other Hydra resources.

function ParticleSystem:play(mode)
    local points = self.info.pathPoints or {}
    if mode ~= nil and mode ~= -1 and mode ~= 3 then
        self.pathMode = mode
    elseif self.pathMode == -1 then
        self.pathMode = self.info.pathMode or 0
    end
    if #points < 2 then
        self.pathPlaying = false
        return
    end
    self:fireAt(Vector2.new(points[1][1], points[1][2]))
    self.pathPlaying = true
    self.pathIndex = 1
    self.pathElapsed = 0
    self.pathReverse = false
    self.pathStep = (self.info.pathDuration or 0) / #points
    if self.pathStep <= 0 then
        self.pathStep = 0.05
    end
end

function ParticleSystem:updatePlay(dt)
    if not self.pathPlaying then
        return
    end
    local points = self.info.pathPoints
    self.pathElapsed += dt
    while self.pathElapsed > self.pathStep do
        self.pathElapsed -= self.pathStep
        if self.pathMode == 0 then
            self.pathIndex += 1
            if self.pathIndex >= #points then
                self.pathPlaying = false
                return
            end
        elseif self.pathMode == 1 then
            self.pathIndex = self.pathIndex % (#points - 1) + 1
        elseif self.pathMode == 2 then
            if not self.pathReverse then
                self.pathIndex += 1
                if self.pathIndex > #points then
                    self.pathIndex = #points
                    self.pathReverse = true
                end
            elseif self.pathIndex == 1 then
                self.pathReverse = false
            else
                self.pathIndex -= 1
            end
        else
            self.pathPlaying = false
            return
        end
    end
    if self.pathIndex >= #points then
        return
    end
    local first, nextPoint = points[self.pathIndex], points[self.pathIndex + 1]
    local origin = Vector2.new(first[1], first[2])
    local delta = Vector2.new(nextPoint[1], nextPoint[2]) - origin
    if delta:Dot(delta) > 0.000000476837158203125 then
        delta = delta.Unit
    end
    self:setPosition(origin + delta * (self.pathElapsed / self.pathStep), false)
end

function ParticleSystem:step(dt)
    self.ticks += 1
    local i = self.info
    if self.age >= 0 then
        local previousAge = self.age
        self.age += dt
        if self.age >= i.lifetime and self.ticks > 1 then
            self.age = previousAge == 0 and i.lifetime or -2
        end
    end
    if self.pathPlaying then
        self:updatePlay(dt)
    end
    for n = #self.particles, 1, -1 do
        local p = self.particles[n]
        p.age += dt
        if p.age >= p.lifetime * self.lifetimeScale then
            p.sprite.gui.Visible = false
            table.insert(self.spritePool, p.sprite)
            table.remove(self.particles, n)
        else
            local radial = p.position - self.position
            radial = radial:Dot(radial) > 0.000000476837158203125 and radial.Unit or radial
            local tangent = Vector2.new(-radial.Y, radial.X)
            p.velocity += (radial * p.radial + tangent * p.tangential + Vector2.new(0, p.gravity)) * dt
            p.position += p.velocity * self.scale
            self:drawParticle(p)
        end
    end
    if self.age ~= -2 then
        local amount = self.residue + i.emission * dt
        local count = math.floor(amount)
        self.residue = amount - count
        for _ = 1, math.min(count, self.limit - #self.particles) do
            self:spawn()
        end
    end
    self.previous = self.position
end

-- Roblox frame rates vary; use fixed native-style updates rather than
-- applying the native per-tick movement once per arbitrary render frame.

function ParticleSystem:tick(dt)
    self.accumulator += math.clamp(dt, 0, 0.25)
    while self.accumulator >= 1 / 60 do
        self.accumulator -= 1 / 60
        self:step(1 / 60)
    end
end

function ParticleSystem:destroy()
    self:stop(true)
    for _, sprite in self.spritePool do
        sprite:destroy()
    end
    table.clear(self.spritePool)
end
return ParticleSystem
