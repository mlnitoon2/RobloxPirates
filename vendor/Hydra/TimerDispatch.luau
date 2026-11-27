local TimerDispatch = {}
TimerDispatch.__index = TimerDispatch

function TimerDispatch.new()
    return setmetatable({ time = 0, nextId = 0, timers = {} }, TimerDispatch)
end

function TimerDispatch:add(delay, callback, interval)
    assert(delay >= 0 and (interval == nil or interval > 0), "invalid timer")
    self.nextId += 1
    self.timers[self.nextId] = { at = self.time + delay, callback = callback, interval = interval }
    return self.nextId
end

function TimerDispatch:remove(id)
    self.timers[id] = nil
end

function TimerDispatch:tick(dt)
    self.time += math.max(0, dt)
    local ready = {}
    for id, t in pairs(self.timers) do
        if t.at <= self.time then
            table.insert(ready, id)
        end
    end
    table.sort(ready, function(a, b)
        local x, y = self.timers[a], self.timers[b]
        if x.at == y.at then
            return a < b
        end
        return x.at < y.at
    end)
    for _, id in ipairs(ready) do
        local t = self.timers[id]
        if t then
            if t.interval then
                t.at += t.interval * math.max(1, math.floor((self.time - t.at) / t.interval) + 1)
            else
                self.timers[id] = nil
            end
            t.callback()
        end
    end
end
return TimerDispatch
