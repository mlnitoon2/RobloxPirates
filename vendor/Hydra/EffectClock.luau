local EffectClock = {}

-- AESoundWrap::prepare: one trigger per active interval, including muted
-- intervals. The end is exclusive, negative end means unbounded.

function EffectClock.sound(state, time, startTime, endTime, muted)
    if state.lastTime and time < state.lastTime then
        state.fired = false
    end
    state.lastTime = time
    if time < startTime or (endTime >= 0 and time >= endTime) then
        state.fired = false
        return false
    end
    if state.fired then
        return false
    end
    state.fired = true
    return not muted
end

function EffectClock.particle(time, startTime, endTime, enabled)
    return enabled and time >= startTime and (endTime < 0 or time < endTime)
end

-- Seeking into an active sound interval must not replay an elapsed one-shot.

function EffectClock.seek(time, startTime, endTime)
    return { lastTime = time, fired = time >= startTime and (endTime < 0 or time < endTime) }
end

return EffectClock
