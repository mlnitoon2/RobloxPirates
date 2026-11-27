local Signal = {}
Signal.__index = Signal

function Signal.new()
    return setmetatable({ event = Instance.new("BindableEvent") }, Signal)
end

function Signal:Connect(fn)
    return self.event.Event:Connect(fn)
end

function Signal:Fire(...)
    self.event:Fire(...)
end

function Signal:Destroy()
    self.event:Destroy()
end
return Signal
