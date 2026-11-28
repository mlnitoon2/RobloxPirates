-- ARM ParticleRNG recurrence from HydraLegacy; all operations wrap at uint32.
local ParticleRNG = {}
ParticleRNG.__index = ParticleRNG

function ParticleRNG.new(seed)
    local a = bit32.band(seed or 5489, 0xffffffff)
    return setmetatable({
        a = a,
        b = bit32.bxor(a, 0x9e3779b9),
        c = bit32.bxor(a, 0x243f6a88),
        d = bit32.bxor(a, 0xb7e15162),
    }, ParticleRNG)
end

function ParticleRNG:next()
    self.d = bit32.band(self.d + bit32.bnot(self.a), 0xffffffff)
    self.c = bit32.band(
        self.c + bit32.bxor(bit32.lshift(self.d, 8), bit32.arshift(self.d, 24)),
        0xffffffff
    )
    self.b = bit32.band(
        self.b + bit32.bxor(bit32.lshift(self.c, 16), bit32.arshift(self.c, 16)),
        0xffffffff
    )
    self.a = bit32.band(
        self.a + bit32.bxor(bit32.lshift(self.b, 24), bit32.arshift(self.b, 8)),
        0xffffffff
    )
    return self.a
end

return ParticleRNG
