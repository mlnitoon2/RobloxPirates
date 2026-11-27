local Players = game:GetService("Players")
local Rules = require(script.Parent.Rules)
local ProfileService = {}
ProfileService.__index = ProfileService
function ProfileService.new(playerState, static)
    return setmetatable(
        { state = playerState, catalogue = Rules.catalogue(static), ready = {}, busy = {}, limits = {} },
        ProfileService
    )
end
local function clone(v)
    if type(v) ~= "table" then
        return v
    end
    local result = {}
    for k, x in pairs(v) do
        result[k] = clone(x)
    end
    return result
end
function ProfileService:load(player)
    if self.ready[player] ~= nil then
        return
    end
    self.ready[player] = false
    local ok, loaded = pcall(self.state.Init, player)
    if not ok or not loaded or player.Parent ~= Players then
        return
    end
    local source = self.state.Get(player, "Pirates")
    if type(source) ~= "table" then
        player:Kick("Invalid player profile")
        return
    end
    local data = clone(source)
    Rules.initialize(data, self.catalogue, os.time(), player.DisplayName)
    if not self.state.Set(player, "Pirates", data) then
        player:Kick("Failed to initialize profile")
        return
    end
    self.ready[player] = true
end
function ProfileService:remove(player)
    self.ready[player] = nil
    self.busy[player] = nil
    self.limits[player] = nil
end
function ProfileService:allow(player)
    local now = os.clock()
    local limit = self.limits[player] or { tokens = 12, at = now }
    limit.tokens = math.min(12, limit.tokens + (now - limit.at) * 6)
    limit.at = now
    self.limits[player] = limit
    if limit.tokens < 1 then
        return false
    end
    limit.tokens -= 1
    return true
end
function ProfileService:snapshot(player)
    if
        not self.ready[player]
        or player.Parent ~= Players
        or not self.state.IsPlayerDataReady(player)
    then
        return nil
    end
    return self.state.Get(player, "Pirates")
end
function ProfileService:request(player, cmd, params)
    if player.Parent ~= Players then
        return { success = false, message = "Player disconnected" }
    end
    if type(cmd) ~= "string" or #cmd > 64 or type(params) ~= "table" or not self:allow(player) then
        return { success = false, message = "Invalid or rate-limited request" }
    end
    local n = 0
    for key, value in pairs(params) do
        n += 1
        if
            n > 12
            or type(key) ~= "string"
            or #key > 40
            or (type(value) ~= "number" and type(value) ~= "boolean" and type(value) ~= "string")
            or (type(value) == "string" and #value > 120)
        then
            return { success = false, message = "Invalid parameters" }
        end
    end
    if self.busy[player] then
        return { success = false, message = "Request in progress" }
    end
    self.busy[player] = true
    local ok, result = pcall(function()
        local source = self:snapshot(player)
        if not source then
            return { success = false, message = "Profile unavailable" }
        end
        if cmd == "gs_player" then
            return { success = true, data = clone(source) }
        end
        local data = clone(source)
        local accepted, detail = Rules.apply(data, self.catalogue, cmd, params, os.time())
        if not accepted then
            return { success = false, message = detail }
        end
        data.revision = (data.revision or 0) + 1
        -- One atomic root replacement: no mutation of a live Get() table, no
        -- duplicate in-memory player DB, and no manual DataStore writes per action.
        if not self.state.Set(player, "Pirates", data) then
            return { success = false, message = "Profile write failed" }
        end
        return { success = true, data = data, result = detail }
    end)
    self.busy[player] = nil
    if not ok then
        warn("Pirates request failed", cmd, result)
        return { success = false, message = "Request failed" }
    end
    return result
end
return ProfileService
