-- Client simulation translated from reconstructed rp::diving_game::DivingGame.
local DivingGame = {}
DivingGame.__index = DivingGame

function DivingGame.new(seed)
    local self = setmetatable({ rng = Random.new(seed), duration = 20 }, DivingGame)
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
    table.insert(self.items, { kind = "Gear", x = self.rng:NextNumber(238, 402), y = 277 })
    if self.shape % 3 == 0 then
        table.insert(self.items, { kind = "Mine", x = self.rng:NextNumber(238, 402), y = 277 })
    end
end

function DivingGame:SaveYourself()
    self.finished = true
    self.direction = 0
end

function DivingGame:tick(dt)
    if self.finished or dt <= 0 then
        return
    end
    dt = math.min(dt, 0.1)
    self.elapsed += dt
    self.remaining = math.max(0, self.remaining - dt)
    self.targetX = math.clamp(self.targetX + self.direction * 180 * dt, 238, 402)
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
    if self.remaining <= 0 then
        self:SaveYourself()
    end
end
return DivingGame
