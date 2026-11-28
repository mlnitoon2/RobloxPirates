-- GUI particle simulator based on HydraLegacy PSI parameters.
local Sprite = require(script.Parent.Sprite)
local ParticleSystem = {}
ParticleSystem.__index = ParticleSystem

function ParticleSystem.new(parent, resources, info, texture, seed, limit)
    local cell = resources:raw(texture)
    return setmetatable({
        parent = parent,
        resources = resources,
        info = info,
        cell = cell,
        rng = seed and Random.new(seed) or Random.new(),
        limit = limit or 512,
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
    }, ParticleSystem)
end

function ParticleSystem:fire()
    self.age = self.info.lifetime == -1 and -1 or 0
end

function ParticleSystem:fireAt(p)
    self.position = p
    self.previous = p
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

function ParticleSystem:spawn()
    local i, r = self.info, self.rng
    local function range(a)
        return r:NextNumber(math.min(a[1], a[2]), math.max(a[1], a[2]))
    end
    local function vary(a, b, v)
        return a + (b - a) * v * r:NextNumber()
    end
    local lifetime = range(i.particleLife)
    if lifetime <= 0 then
        return
    end
    local pos = self.previous:Lerp(self.position, r:NextNumber())
        + Vector2.new(r:NextNumber(-2, 2), r:NextNumber(-2, 2)) * self.scale
    r:NextNumber(-2, 2)
    local angle = i.direction - math.pi / 2 + r:NextNumber(-i.spread / 2, i.spread / 2)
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
    table.insert(self.particles, {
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
    })
end

function ParticleSystem:setLifetimeScale(scale)
    assert(scale > 0 and scale < math.huge, "Invalid lifetime scale")
    self.lifetimeScale = scale
end

function ParticleSystem:setVisible(visible)
    self.visible = visible
    if not visible then
        for _, particle in self.particles do
            particle.sprite.gui.Visible = false
        end
    end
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
    for n = #self.particles, 1, -1 do
        local p = self.particles[n]
        p.age += dt
        if p.age >= p.lifetime * self.lifetimeScale then
            p.sprite.gui.Visible = false
            table.insert(self.spritePool, p.sprite)
            table.remove(self.particles, n)
        else
            local radial = p.position - self.position
            radial = radial.Magnitude > 1e-6 and radial.Unit or Vector2.zero
            local tangent = Vector2.new(-radial.Y, radial.X)
            p.velocity += (radial * p.radial + tangent * p.tangential + Vector2.new(0, p.gravity)) * dt
            p.position += p.velocity * self.scale
            local u = p.age / p.lifetime
            local size = (p.size + (i.sizeEnd - p.size) * u) * self.scale
            local spin = p.spin + (i.spinEnd - p.spin) * u
            local color = {}
            for k = 1, 4 do
                color[k] = math.clamp(p.color[k] + (i.colorEnd[k] - p.color[k]) * u, 0, 1)
            end
            p.sprite:pose(
                p.position.X - self.cell.w * size / 2,
                p.position.Y - self.cell.h * size / 2,
                size,
                size,
                math.deg(spin),
                self.visible and color[4] * self.alpha or 0,
                self.z,
                Color3.new(
                    color[1] * self.color.R,
                    color[2] * self.color.G,
                    color[3] * self.color.B
                )
            )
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
