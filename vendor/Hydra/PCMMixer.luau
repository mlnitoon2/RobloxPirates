-- Portable PCM reference mixer; Roblox playback uses uploaded audio instead.
local Mixer = {}
Mixer.__index = Mixer

function Mixer.new(rate)
    rate = rate or 44100
    assert(rate >= 1000 and rate <= 384000 and rate % 1 == 0)
    return setmetatable(
        {
            rate = rate,
            voices = {},
            completion = {},
            nextId = 1,
            master = 1,
            globallyPaused = false,
        },
        Mixer
    )
end

function Mixer:play(sound, loop, volume, pan)
    assert(
        (sound.channels == 1 or sound.channels == 2)
            and sound.sampleRate > 0
            and #sound.samples > 0
            and #sound.samples % sound.channels == 0
    )
    assert(
        math.abs(volume or 1) < math.huge and math.abs(pan or 0) < math.huge,
        "Invalid gain or pan"
    )
    local id = self.nextId
    self.nextId += 1
    self.voices[id] = {
        sound = sound,
        position = 0,
        loop = loop == true,
        paused = false,
        volume = math.clamp(volume or 1, 0, 1),
        pan = math.clamp(pan or 0, -1, 1),
        pitch = 1,
    }
    return id
end

function Mixer:stop(id)
    self.voices[id], self.completion[id] = nil, nil
end

function Mixer:playing(id)
    return self.voices[id] ~= nil
end

function Mixer:paused(id)
    return self.voices[id] ~= nil and self.voices[id].paused
end

function Mixer:pause(id, value)
    if self.voices[id] then
        self.voices[id].paused = value ~= false
    end
end

function Mixer:pauseAll(value)
    self.globallyPaused = value == true
end

function Mixer:setMasterVolume(value)
    assert(math.abs(value) < math.huge)
    self.master = math.clamp(value, 0, 1)
end

function Mixer:setVolume(id, value)
    if self.voices[id] then
        assert(math.abs(value) < math.huge, "Invalid gain")
        self.voices[id].volume = math.clamp(value, 0, 1)
    end
end

function Mixer:setPan(id, value)
    assert(math.abs(value) < math.huge, "Invalid pan")
    if self.voices[id] then
        self.voices[id].pan = math.clamp(value, -1, 1)
    end
end

function Mixer:setPitch(id, value)
    assert(value > 0 and value <= 16)
    if self.voices[id] then
        self.voices[id].pitch = value
    end
end

function Mixer:setLoop(id, value)
    if self.voices[id] then
        self.voices[id].loop = value == true
    end
end

function Mixer:onVoiceFinished(id, callback)
    self.completion[id] = self.voices[id] and callback or nil
end

function Mixer:stopAll()
    table.clear(self.voices)
    table.clear(self.completion)
end

function Mixer:sampleRate()
    return self.rate
end

function Mixer:mix(frames)
    assert(frames >= 0 and frames <= 10000000 and frames % 1 == 0)
    local out = table.create(frames * 2, 0)
    if self.globallyPaused then
        return out
    end
    local ids, done = {}, {}
    for id in self.voices do
        table.insert(ids, id)
    end
    table.sort(ids)
    for _, id in ids do
        local v = self.voices[id]
        if v.paused then
            continue
        end
        local s = v.sound
        local count = #s.samples / s.channels
        local step = s.sampleRate / self.rate * v.pitch
        for i = 0, frames - 1 do
            if v.position >= count then
                if not v.loop then
                    break
                end
                v.position %= count
            end
            local a = math.floor(v.position)
            local b = a + 1 < count and a + 1 or (v.loop and 0 or a)
            local t = v.position - a
            for ch = 0, 1 do
                local c = s.channels == 1 and 0 or ch
                local x, y = s.samples[a * s.channels + c + 1], s.samples[b * s.channels + c + 1]
                local pan = ch == 0 and 1 - math.max(0, v.pan) or 1 + math.min(0, v.pan)
                local at = i * 2 + ch + 1
                out[at] += (x + (y - x) * t) * v.volume * self.master * pan
            end
            v.position += step
        end
        if not v.loop and v.position >= count then
            table.insert(done, id)
        end
    end
    for _, id in done do
        self.voices[id] = nil
    end
    for i, value in out do
        out[i] = math.clamp(value, -1, 1)
    end
    for _, id in done do
        local callback = self.completion[id]
        self.completion[id] = nil
        if callback then
            callback(id)
        end
        if self.finished then
            self.finished(id)
        end
    end
    return out
end
return Mixer
