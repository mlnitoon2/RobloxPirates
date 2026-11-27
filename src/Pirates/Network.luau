local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Network = {}
Network.__index = Network

function Network.new()
    return setmetatable(
        { profile = nil, client = nil, object = nil, handlers = {}, status = "idle" },
        Network
    )
end

function Network:login()
    if self.profile then
        return true
    end
    self.status = "authenticating"
    local name = Players.LocalPlayer.Name
    local auth = ReplicatedStorage:WaitForChild("AuthLogin", 15)
    if not auth then
        self.status = "failed"
        return false, "Login service unavailable"
    end
    local ok, result = pcall(function()
        return auth:InvokeServer(name, name)
    end)
    if not ok or type(result) ~= "table" or not result.success then
        self.status = "failed"
        return false, type(result) == "table" and result.message or "Login failed"
    end
    self.profile = result
    self.status = "roblox"
    local folder = ReplicatedStorage:FindFirstChild("SmartBlox")
    if not folder or not folder:FindFirstChild("SmartBloxClient") then
        return true
    end
    local deadline = os.clock() + 10
    while ReplicatedStorage:GetAttribute("PiratesSFSAvailable") == nil and os.clock() < deadline do
        task.wait(0.05)
    end
    if ReplicatedStorage:GetAttribute("PiratesSFSAvailable") ~= true then
        return true, "SmartBlox unavailable"
    end
    local connected, err = pcall(function()
        local Client = require(folder.SmartBloxClient)
        local Object = require(folder.Types.SmartBloxObject)
        Client.Init()
        self.client, self.object = Client, Object
        for cmd, callback in pairs(self.handlers) do
            Client:addRequestHandler(cmd, callback)
        end
        local data = Object.new()
        data:putUtfString("username", name)
        data:putUtfString("password", name)
        Client:login(data)
        local untilTime = os.clock() + 10
        while not Client:isConnected() and os.clock() < untilTime do
            task.wait(0.05)
        end
        assert(Client:isConnected(), "SmartBlox login timeout")
        self.status = "connected"
    end)
    if not connected then
        self.client = nil
        self.object = nil
        self.status = "roblox"
        warn("SmartBlox:", err)
    end
    return true
end

function Network:on(command, handler)
    self.handlers[command] = handler
    if self.client then
        self.client:addRequestHandler(command, handler)
    end
end

function Network:send(command, params, callback)
    if self.status ~= "connected" or not self.client then
        return false, "SmartBlox not connected"
    end
    local object = self.object.new()
    for k, v in pairs(params or {}) do
        if type(v) == "boolean" then
            object:putBool(k, v)
        elseif type(v) == "string" then
            object:putUtfString(k, v)
        elseif type(v) == "number" and v % 1 == 0 and v >= -2147483648 and v <= 2147483647 then
            object:putInt(k, v)
        elseif type(v) == "number" then
            object:putDouble(k, v)
        else
            return false, "Unsupported parameter: " .. k
        end
    end
    local ok, err = pcall(function()
        self.client:send(command, object, callback)
    end)
    return ok, err
end
return Network
