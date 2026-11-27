-- One render connection for all active animation players. Disconnect when idle.
local RunService = game:GetService("RunService")
local Scheduler = {}
local callbacks = {}
local connection

local function stopIfIdle()
    if next(callbacks) == nil and connection then
        connection:Disconnect()
        connection = nil
    end
end

function Scheduler.connect(callback)
    local token = { Connected = true }
    function token:Disconnect()
        if not self.Connected then
            return
        end
        self.Connected = false
        callbacks[self] = nil
        stopIfIdle()
    end
    callbacks[token] = callback
    if not connection then
        connection = RunService.PreRender:Connect(function(dt)
            for key, fn in pairs(table.clone(callbacks)) do
                if key.Connected then
                    local ok, err = pcall(fn, dt)
                    if not ok then
                        key:Disconnect()
                        warn("Hydra render callback:", err)
                    end
                end
            end
        end)
    end
    return token
end
return Scheduler
