local SoundService = game:GetService("SoundService")
local SoundEngine = {}
SoundEngine.__index = SoundEngine
function SoundEngine.new(resources)
    return setmetatable({ resources = resources, voices = {} }, SoundEngine)
end
function SoundEngine:play(path, loop, volume)
    local id = self.resources:image(path)
    if id == "" then
        return nil
    end
    local s = Instance.new("Sound")
    s.SoundId = id
    s.Looped = loop == true
    s.Volume = volume or 1
    s.Parent = SoundService
    self.voices[s] = true
    s.Ended:Connect(function()
        self.voices[s] = nil
        s:Destroy()
    end)
    s:Play()
    return s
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
