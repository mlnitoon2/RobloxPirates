local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerState = require(ReplicatedStorage.Libraries.PlayerState.PlayerStateClient)

local ProfileClient = {}
ProfileClient.__index = ProfileClient

function ProfileClient.new()
    return setmetatable({
        data = nil,
        changed = Instance.new("BindableEvent"),
        busy = false,
    }, ProfileClient)
end

local function copy(value)
    if type(value) ~= "table" then
        return value
    end
    local result = {}
    for key, child in value do
        result[key] = copy(child)
    end
    return result
end

function ProfileClient:accept(profile)
    if type(profile) ~= "table" or type(profile.revision) ~= "number" then
        return
    end

    if self.data and profile.revision <= self.data.revision then
        return
    end

    -- Keep a stable local snapshot; PlayerState returns live table references.
    self.data = copy(profile)
    if self.waitingRevision and profile.revision >= self.waitingRevision then
        self.waitingRevision = nil
    end
    self.changed:Fire(self.data)
end

function ProfileClient:preview()
    if PlayerState.IsReady() then
        self:accept(PlayerState.Get("Pirates"))
        return self.data
    end
end

function ProfileClient:connect()
    self.remote = ReplicatedStorage:WaitForChild("GameRequest", 10)

    if not self.remote then
        return false, "Game request service unavailable"
    end

    local deadline = os.clock() + 10

    while not PlayerState.IsReady() and os.clock() < deadline do
        task.wait(0.05)
    end

    if not PlayerState.IsReady() then
        return false, "Player data is loading"
    end

    if not self.connection then
        self.connection = PlayerState.OnChanged("Pirates", function(profile)
            self:accept(profile)
        end)
    end

    self:accept(PlayerState.Get("Pirates"))

    if not self.data or not self.connection then
        return false, "Player data unavailable"
    end

    return self:request("gs_player", {})
end

function ProfileClient:request(command, parameters)
    if self.busy or not self.remote then
        return false, "Please wait"
    end

    if self.waitingRevision then
        self:accept(PlayerState.Get("Pirates"))
        if self.waitingRevision then
            return false, "Waiting for player data to synchronize"
        end
    end

    self.busy = true

    local success, response = pcall(function()
        return self.remote:InvokeServer(command, parameters or {})
    end)

    if not success or type(response) ~= "table" then
        self.busy = false
        return false, "Request failed"
    end

    if not response.success then
        self.busy = false
        return false, response.message or "Request rejected"
    end

    if type(response.revision) ~= "number" then
        self.busy = false
        return false, "Missing profile revision"
    end

    -- Wait for the acknowledged revision to arrive through PlayerState Replica.
    local deadline = os.clock() + 5

    while (not self.data or self.data.revision < response.revision) and os.clock() < deadline do
        task.wait(0.05)
    end

    if PlayerState.IsReady() then
        self:accept(PlayerState.Get("Pirates"))
    end

    self.busy = false

    if not self.data or self.data.revision < response.revision then
        -- The action was committed. Report acknowledgement, and prevent further
        -- requests based on a stale inventory until the replica catches up.
        self.waitingRevision = response.revision
        return true, "Action accepted; waiting for player data to synchronize", response.result
    end

    return true, "", response.result
end

function ProfileClient:destroy()
    if self.connection then
        self.connection:Disconnect()
        self.connection = nil
    end

    self.changed:Destroy()
end

return ProfileClient
