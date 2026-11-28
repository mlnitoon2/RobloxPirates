-- Reconstructed MenuRuntime swipe state; coordinates are logical menu pixels.
local Swipe = {}
Swipe.__index = Swipe

function Swipe.new(properties)
    return setmetatable(
        {
            properties = properties,
            offset = tonumber(properties.offset) or 0,
            delta = 0,
            velocity = 0,
            dragging = false,
            moved = false,
        },
        Swipe
    )
end

function Swipe:clamp(value)
    local low = tonumber(self.properties.minOffset) or -100000
    local high = tonumber(self.properties.maxOffset) or 100000
    if low <= high then
        return math.clamp(value, low, high)
    end
    return self.offset
end

function Swipe:setScrollOffset(value)
    self.offset = self:clamp(value)
    self.delta, self.velocity = 0, 0
    self.properties.scrollTarget = nil
end

function Swipe:setScrollSize(value)
    self.properties.scrollSize = math.max(0, value)
    self.properties.minOffset = -self.properties.scrollSize
    self.properties.maxOffset = 0
    self:setScrollOffset(self.offset)
end

function Swipe:start(input, coordinate)
    if self.dragging then
        return false
    end
    self.dragging, self.moved = true, false
    self.input, self.origin, self.previous = input, coordinate, coordinate
    self.delta, self.velocity = 0, 0
    self.properties.scrollTarget = nil
    return true
end

function Swipe:drag(input, coordinate)
    if not self.dragging or self.input ~= input then
        return
    end
    local delta = coordinate - self.previous
    self.previous = coordinate
    self.moved = self.moved or math.abs(coordinate - self.origin) >= 6
    self.delta += delta
    self.offset = self:clamp(self.offset + delta)
end

function Swipe:finish(input, cancelled)
    if not self.dragging or self.input ~= input then
        return false
    end
    self.dragging, self.input = false, nil
    if cancelled then
        self.delta, self.velocity = 0, 0
    end
    return self.moved
end

function Swipe:tick(dt)
    if dt <= 0 then
        return
    end
    local p = self.properties
    if self.dragging then
        self.velocity = self.delta / math.max(dt, 0.001)
        self.delta = 0
    elseif tonumber(p.scrollTarget) then
        local target = self:clamp(tonumber(p.scrollTarget))
        self.offset += (target - self.offset) * math.min(1, dt * 12)
        if math.abs(self.offset - target) < 0.5 then
            self.offset = target
            p.scrollTarget = nil
        end
        self.velocity = 0
    elseif
        (p.momentum == true or p.momentum == 1 or (p.momentum == nil and p.mode == 1))
        and math.abs(self.velocity) > 1
    then
        local target = self.offset + self.velocity * dt
        self.offset = self:clamp(target)
        if self.offset ~= target then
            self.velocity = 0
        end
        self.velocity *= math.exp(-8 * dt)
    end
end

return Swipe
