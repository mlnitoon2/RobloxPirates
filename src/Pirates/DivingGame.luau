-- Client simulation translated from reconstructed rp::diving_game::DivingGame.
local DivingGame = {}
DivingGame.__index = DivingGame

-- Deterministic simulation shared by the client and server. All arithmetic
-- remains within exactly representable integers on both runtimes.
DivingGame.STEP = 1 / 30

function DivingGame.random(seed)
    local state = math.floor(seed or 1) % 2147483647
    if state <= 0 then
        state = 1
    end
    return {
        NextInteger = function(_, lo, hi)
            state = (state * 16807) % 2147483647
            return lo + state % (hi - lo + 1)
        end,
    }
end

function DivingGame.new(seed, duration)
    local self =
        setmetatable({ rng = DivingGame.random(seed), duration = duration or 20 }, DivingGame)
    self:Reset()
    return self
end

function DivingGame:Reset()
    self.x = 320
    self.targetX = 320
    self.y = 144
    self.gears = 0
    self.level = 1
    self.shape = 0
    self.elapsed = 0
    self.remaining = self.duration
    self.finished = false
    self.mineHit = nil
    self.confirmed = false
    self.pressed = false
    self.direction = 0
    self.items = {}
    self:InitLevel()
end

function DivingGame:InitLevel()
    self.speed = 95 + 25 * self.level
    self.spawn = 0.3
end

function DivingGame:NextLevel()
    self.level += 1
    self:InitLevel()
end

function DivingGame:NextShape()
    self.shape += 1
    local y = 277
    -- Reserve enough room for both sprites, including items from the
    -- preceding wave. If all lanes are blocked, skip the spawn.
    local function spawn(kind)
        local lanes = { 238, 279, 320, 361, 402 }
        local available = {}
        for _, x in lanes do
            local clear = true
            for _, other in self.items do
                if math.abs(other.x - x) < 40 and math.abs(other.y - y) < 40 then
                    clear = false
                    break
                end
            end
            if clear then
                table.insert(available, x)
            end
        end
        if #available > 0 then
            table.insert(
                self.items,
                { kind = kind, x = available[self.rng:NextInteger(1, #available)], y = y }
            )
        end
    end
    spawn("Gear")
    if self.shape % 3 == 0 then
        spawn("Mine")
    end
end

function DivingGame:SaveYourself()
    self.finished = true
    self.pressed = false
    self.direction = 0
end

function DivingGame:ConfirmDiveFinish()
    if self.finished then
        self.confirmed = true
    end
end

function DivingGame:moveDiver(direction, seconds)
    self.targetX = math.clamp(self.targetX + direction * 180 * seconds, 238, 402)
end

function DivingGame:wasLeftButtonTouched(x, y)
    return y >= 340 and x < 300
end

function DivingGame:wasRightButtonTouched(x, y)
    return y >= 340 and x > 340
end

function DivingGame:wasExitButtonTouched(x, y)
    return y >= 340 and x >= 300 and x <= 340
end

function DivingGame:CheckMenuButtonStates(x, y)
    self.direction = self:wasLeftButtonTouched(x, y) and -1
        or self:wasRightButtonTouched(x, y) and 1
        or 0
    if self.direction == 0 and y < 340 then
        self.targetX = math.clamp(x, 238, 402)
    end
end

function DivingGame:touchDown(x, y)
    if not self.finished then
        self.pressed = true
        self:CheckMenuButtonStates(x, y)
    end
end

function DivingGame:touchDrag(x, y)
    if self.pressed and not self.finished then
        self:CheckMenuButtonStates(x, y)
    end
end

function DivingGame:touchUp(x, y)
    if self.finished then
        self:ConfirmDiveFinish()
        return
    end
    if self:wasExitButtonTouched(x, y) then
        self:SaveYourself()
    elseif not self.pressed then
        if self:wasLeftButtonTouched(x, y) then
            self:moveDiver(-1, 0.25)
        elseif self:wasRightButtonTouched(x, y) then
            self:moveDiver(1, 0.25)
        else
            self.targetX = math.clamp(x, 238, 402)
        end
    end
    self:touchCancel()
end

function DivingGame:touchCancel()
    self.pressed = false
    self.direction = 0
end

function DivingGame:tick(dt)
    if self.finished or dt <= 0 then
        return
    end
    dt = math.min(dt, 0.1)
    self.elapsed += dt
    self.remaining = math.max(0, self.remaining - dt)
    self:moveDiver(self.direction, dt)
    self.x += math.clamp(self.targetX - self.x, -240 * dt, 240 * dt)
    if math.floor(self.elapsed / 8) + 1 > self.level then
        self:NextLevel()
    end
    self.spawn -= dt
    if self.spawn <= 0 then
        self:NextShape()
        self.spawn += 0.65
    end
    local i = 1
    while i <= #self.items do
        local item = self.items[i]
        item.y -= self.speed * dt
        if math.abs(item.x - self.x) < 18 and math.abs(item.y - self.y) < 21 then
            if item.kind == "Mine" then
                self.mineHit = { x = item.x, y = item.y }
                table.remove(self.items, i)
                self:SaveYourself()
                return
            end
            self.gears += 1
            table.remove(self.items, i)
        elseif item.y < 20 then
            table.remove(self.items, i)
        else
            i += 1
        end
    end
    if self.remaining <= 0.000001 then
        self.remaining = 0
        self:SaveYourself()
    end
end
-- Record one printable character per 30 Hz step. The recorded target is
-- an input, not a score; the same movement speed and collisions are replayed.

function DivingGame:recordStep()
    self:moveDiver(self.direction, DivingGame.STEP)
    local n = math.clamp(math.floor((self.targetX - 238) / 2 + 0.5), 0, 82)
    self.targetX = 238 + n * 2
    local direction = self.direction
    self.direction = 0
    self:tick(DivingGame.STEP)
    if not self.finished then
        self.direction = direction
    end
    return string.char(33 + n)
end

function DivingGame.replay(seed, duration, trace)
    if type(trace) ~= "string" or #trace > math.floor(duration * 30 + 0.5) then
        return nil
    end
    local sim = DivingGame.new(seed, duration)
    for i = 1, #trace do
        local n = string.byte(trace, i) - 33
        if n < 0 or n > 82 or sim.finished then
            return nil
        end
        sim.targetX = 238 + n * 2
        sim:tick(DivingGame.STEP)
    end
    return sim.gears
end
-- One weighted salvage roll for each collected gear. Every original material
-- can drop, but diamonds, clocks and sonar are much less common.
local loot = {
    { 1, 16, 2, 5 },
    { 2, 22, 3, 7 },
    { 3, 19, 2, 6 },
    { 4, 12, 3, 9 },
    { 5, 7, 1, 4 },
    { 6, 5, 1, 3 },
    { 7, 6, 1, 4 },
    { 8, 6, 1, 4 },
    { 9, 1, 1, 1 },
    { 10, 4, 1, 3 },
    { 11, 1, 1, 1 },
    { 12, 1, 1, 1 },
}

function DivingGame.rewards(gears, seed, multiplier, vip)
    local rng = DivingGame.random(seed)
    local grants = {}
    for _ = 1, gears do
        local roll = rng:NextInteger(1, 100)
        for _, row in loot do
            roll -= row[2]
            if roll <= 0 then
                local key = tostring(row[1])
                grants[key] = (grants[key] or 0)
                    + rng:NextInteger(row[3], row[4]) * (multiplier or 1)
                break
            end
        end
    end
    if vip and grants["4"] then
        grants["4"] = math.floor(grants["4"] * 1.25)
    end
    return grants
end
return DivingGame
