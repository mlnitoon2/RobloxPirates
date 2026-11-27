local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProfileClient = {}
ProfileClient.__index = ProfileClient

function ProfileClient.new()
    return setmetatable(
        { data = nil, changed = Instance.new("BindableEvent"), busy = false },
        ProfileClient
    )
end

function ProfileClient:accept(data)
    if type(data) ~= "table" then
        return
    end
    if self.data and (data.revision or 0) <= (self.data.revision or 0) then
        return
    end
    self.data = data
    self.changed:Fire(data)
end

function ProfileClient:connect()
    local libraries = ReplicatedStorage:WaitForChild("Libraries", 10)
    local packageRoot = libraries and libraries:WaitForChild("PlayerState", 10)
    local module = packageRoot and packageRoot:FindFirstChild("PlayerStateClient")
    if not module then
        return false, "PlayerState client missing"
    end
    self.state = require(module)
    self.remote = ReplicatedStorage:WaitForChild("GameRequest", 10)
    if not self.remote then
        return false, "GameRequest missing"
    end
    local ok, message = self:request("gs_player", {})
    if not ok then
        return false, message
    end
    if not self.connection then
        self.connection = self.state.OnChanged("Pirates", function(value)
            self:accept(value)
        end)
    end
    local replica = self.state.Get("Pirates")
    if replica then
        self:accept(replica)
    end
    return true
end

function ProfileClient:request(command, params)
    if self.busy or not self.remote then
        return false, "Please wait"
    end
    self.busy = true
    local ok, result = pcall(function()
        return self.remote:InvokeServer(command, params or {})
    end)
    self.busy = false
    if not ok or type(result) ~= "table" then
        return false, "Request failed"
    end
    if not result.success then
        return false, result.message or "Request rejected"
    end
    self:accept(result.data)
    return true, "", result.result
end

function ProfileClient:destroy()
    if self.connection then
        self.connection:Disconnect()
    end
    self.changed:Destroy()
end
return ProfileClient
