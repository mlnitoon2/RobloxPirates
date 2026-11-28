local SoundService = game:GetService("SoundService")

local SoundEngine = {}
SoundEngine.__index = SoundEngine

local masterGroups = {}
local channelVolumes = { Music = 1, SFX = 1 }
local SFX_BOOST = 1.5
local warned = {}
local recentClicks = {}
-- Original assets have very different recorded loudness. Compensate
-- quiet cues before applying the player's saved SFX channel volume.
local cueGain = {
    ["dice_roll.wav"] = 10,
    ["dice_bell_temp.wav"] = 9,
    ["menu_button_down.wav"] = 8,
    ["pain_sprinkler_hiss_01.wav"] = 6,
    ["diving_game_swim.wav"] = 4.5,
    ["explosion_02.wav"] = 2.5,
    ["explosion_01.wav"] = 2.8,
    ["sound152_robot_grunt.wav"] = 4,
}

local function resourceGain(path)
    local lower = string.lower(path)
    if lower:find("audio/music/", 1, true) then
        return 1
    end
    return cueGain[lower:match("[^/]+$")] or 7
end
local Debris = game:GetService("Debris")

local function group(kind)
    if masterGroups[kind] then
        return masterGroups[kind]
    end
    local g = Instance.new("SoundGroup")
    g.Name = "Hydra" .. kind
    g.Volume = kind == "SFX" and SFX_BOOST or 1
    g.Parent = SoundService
    masterGroups[kind] = g
    return g
end

function SoundEngine.setChannelVolume(kind, value)
    assert(kind == "Music" or kind == "SFX", "Unknown sound channel")
    local v = math.clamp(value, 0, 1)
    channelVolumes[kind] = v
    -- A perceptual curve avoids near-silent effects at low slider values.
    -- Zero remains a true mute. Music retains the existing linear curve.
    group(kind).Volume = kind == "SFX" and SFX_BOOST * math.sqrt(v) or v
end

function SoundEngine.getChannelVolume(kind)
    return channelVolumes[kind] or 1
end

function SoundEngine.new(resources)
    return setmetatable(
        { resources = resources, voices = {}, volume = 1, muted = false, globallyPaused = false },
        SoundEngine
    )
end

local function updateVolume(engine, voice)
    local master = voice.sound == engine.music and (engine.musicVolume or 1) or engine.volume
    voice.sound.Volume = engine.muted and 0
        or math.clamp(voice.volume * master * (voice.gain or 1), 0, 10)
end

function SoundEngine:play(path, loop, volume, pitch)
    pitch = pitch or 1
    assert(pitch > 0 and pitch <= 16, "Invalid pitch")
    local id = self.resources:image(path)
    if self.destroyed then
        return nil
    end
    if id == "" then
        if not warned[path] then
            warned[path] = true
            warn("[Raft Pirates audio] Missing asset mapping:", path)
        end
        return nil
    end

    if path == "audio/sfx/menu_button_down.wav" then
        local now = os.clock()
        if recentClicks[path] and now - recentClicks[path] < 0.07 then
            return nil
        end
        recentClicks[path] = now
    end
    local sound = Instance.new("Sound")
    sound.SoundId = id
    sound.SoundGroup =
        group(string.find(string.lower(path), "audio/music/", 1, true) and "Music" or "SFX")
    sound.Looped = loop == true
    sound.PlaybackSpeed = pitch
    sound.Parent = SoundService
    -- Report permission/load failures once rather than silently treating a
    -- mapped asset ID as proof that Roblox has allowed playback.
    task.delay(8, function()
        if sound.Parent and not sound.IsLoaded and not warned[id] then
            warned[id] = true
            warn("[Raft Pirates audio] Sound failed to load:", path, id)
        end
    end)

    local voice = {
        sound = sound,
        volume = math.clamp(volume or 1, 0, 1),
        gain = resourceGain(path),
        paused = false,
        started = false,
    }
    self.voices[sound] = voice
    updateVolume(self, voice)

    voice.ended = sound.Ended:Connect(function()
        local callback = voice.finished
        self:stop(sound)
        if callback then
            callback(sound)
        end
    end)

    if not self.globallyPaused then
        sound:Play()
        voice.started = true
    end
    return sound
end

function SoundEngine:onVoiceFinished(sound, callback)
    local voice = self.voices[sound]
    if voice then
        voice.finished = callback
    end
end

function SoundEngine:setMasterVolume(volume)
    assert(math.abs(volume) < math.huge, "Invalid master volume")
    self.volume = math.clamp(volume, 0, 1)
    for _, voice in self.voices do
        updateVolume(self, voice)
    end
end

function SoundEngine:setVolume(soundOrVolume, volume)
    if volume == nil then
        self:setMasterVolume(soundOrVolume)
        return
    end
    local voice = self.voices[soundOrVolume]
    if voice then
        assert(math.abs(volume) < math.huge, "Invalid volume")
        voice.volume = math.clamp(volume, 0, 1)
        updateVolume(self, voice)
    end
end

function SoundEngine:setMuted(muted)
    self.muted = muted
    self:setMasterVolume(self.volume)
end

function SoundEngine:setPitch(sound, pitch)
    assert(pitch > 0 and pitch <= 16, "Invalid pitch")
    if self.voices[sound] then
        sound.PlaybackSpeed = math.clamp(pitch, 0.01, 20)
    end
end

function SoundEngine:setLoop(sound, loop)
    if self.voices[sound] then
        sound.Looped = loop == true
    end
end

function SoundEngine:pause(sound, paused)
    local voice = self.voices[sound]
    if not voice then
        return
    end
    voice.paused = paused ~= false
    if voice.paused or self.globallyPaused then
        sound:Pause()
    else
        if voice.started then
            sound:Resume()
        else
            voice.started = true
            sound:Play()
        end
    end
end

function SoundEngine:paused(sound)
    return self.voices[sound] ~= nil and self.voices[sound].paused
end

function SoundEngine:setPaused(paused)
    self.globallyPaused = paused == true
    for sound, voice in self.voices do
        if self.globallyPaused or voice.paused then
            sound:Pause()
        elseif not sound.IsPlaying then
            if voice.started then
                sound:Resume()
            else
                voice.started = true
                sound:Play()
            end
        end
    end
end

function SoundEngine:pauseAll(paused)
    self:setPaused(paused)
end

function SoundEngine:playing(sound)
    return self.voices[sound] ~= nil
end

function SoundEngine:playSound(path, loop, gain, pitch)
    return self:play(path, loop, gain, pitch)
end

function SoundEngine:streamSound(path, loop, gain, pitch)
    return self:play(path, loop, gain, pitch)
end

function SoundEngine:playMP3(path, loops)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    path = path:match("%.mp3$") and path or path .. ".mp3"
    if self.music and self.musicPath == path and self:playing(self.music) then
        return self.music
    end
    if self.music then
        self:stop(self.music)
    end
    local repeats = loops == nil and -1 or math.floor(loops)
    local sound = self:play(path, repeats ~= 0, 1)
    if not sound then
        return nil
    end
    self.music, self.musicPath = sound, path
    updateVolume(self, self.voices[sound])
    if repeats > 0 then
        self.voices[sound].looped = sound.DidLoop:Connect(function()
            repeats -= 1
            if repeats <= 0 then
                self:setLoop(sound, false)
            end
        end)
    end
    return sound
end

function SoundEngine:stopMP3()
    if self.music then
        self:stop(self.music)
    end
end

function SoundEngine:isMP3Playing()
    return self.music ~= nil
        and self:playing(self.music)
        and not self.globallyPaused
        and not self:paused(self.music)
end

function SoundEngine:setMusicVolume(volume)
    assert(math.abs(volume) < math.huge, "Invalid music volume")
    self.musicVolume = math.clamp(volume, 0, 1)
    if self.music then
        updateVolume(self, self.voices[self.music])
    end
end

function SoundEngine:stop(sound)
    local voice = self.voices[sound]
    if not voice then
        return
    end
    self.voices[sound] = nil
    if self.music == sound then
        self.music, self.musicPath = nil, nil
    end
    if voice.looped then
        voice.looped:Disconnect()
    end
    voice.ended:Disconnect()
    sound:Destroy()
end

function SoundEngine:stopAll()
    for sound in table.clone(self.voices) do
        self:stop(sound)
    end
end

function SoundEngine:destroy()
    self.destroyed = true
    -- Popup destruction must not cut off a one-shot click or effect.
    for sound, voice in table.clone(self.voices) do
        if sound.Looped or voice.paused or not voice.started then
            self:stop(sound)
        else
            self.voices[sound] = nil
            voice.ended:Disconnect()
            if voice.looped then
                voice.looped:Disconnect()
            end
            sound.Ended:Once(function()
                sound:Destroy()
            end)
            Debris:AddItem(sound, 20)
        end
    end
end

return SoundEngine
