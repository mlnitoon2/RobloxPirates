local SoundService = game:GetService("SoundService")
local SoundEngine = {}
SoundEngine.__index = SoundEngine

function SoundEngine.new(resources)
    return setmetatable(
        { resources = resources, voices = {}, volume = 1, muted = false },
        SoundEngine
    )
end

function SoundEngine:play(path, loop, volume)
    local id = self.resources:image(path)
    if id == "" then
        return nil
    end
    local s = Instance.new("Sound")
    s.SoundId = id
    s.Looped = loop == true
    local baseVolume = math.clamp(volume or 1, 0, 10)
    s.Volume = self.muted and 0 or baseVolume * self.volume
    s.Parent = SoundService
    self.voices[s] = baseVolume
    s.Ended:Connect(function()
        self.voices[s] = nil
        s:Destroy()
    end)
    s:Play()
    return s
end

function SoundEngine:setVolume(volume: number)
    self.volume = math.clamp(volume, 0, 1)
    for voice, baseVolume in self.voices do
        voice.Volume = self.muted and 0 or baseVolume * self.volume
    end
end

function SoundEngine:setMuted(muted: boolean)
    self.muted = muted
    self:setVolume(self.volume)
end

function SoundEngine:stop(s)
    if self.voices[s] then
        self.voices[s] = nil
        s:Destroy()
    end
end

function SoundEngine:destroy()
    for s in pairs(self.voices) do
        s:Destroy()
    end
    table.clear(self.voices)
end
return SoundEngine
