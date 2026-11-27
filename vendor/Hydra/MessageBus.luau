local MessageBus = {}
MessageBus.__index = MessageBus

function MessageBus.new()
    return setmetatable({ handlers = {}, queue = {} }, MessageBus)
end

function MessageBus:listen(name, callback)
    local group = self.handlers[name] or {}
    self.handlers[name] = group
    local token = { connected = true, callback = callback }
    table.insert(group, token)
    return {
        Disconnect = function()
            token.connected = false
            local i = table.find(group, token)
            if i then
                table.remove(group, i)
            end
        end,
    }
end

function MessageBus:Send(name, ...)
    local arguments = table.pack(...)
    if type(name) == "table" then
        local message = name
        name = message.name or message.type
        arguments = table.pack(message)
    end
    if type(name) ~= "string" then
        return
    end
    for _, token in ipairs(table.clone(self.handlers[name] or {})) do
        if token.connected then
            token.callback(table.unpack(arguments, 1, arguments.n))
        end
    end
end

function MessageBus:SendQueued(name, ...)
    table.insert(self.queue, { name = name, args = table.pack(...) })
end

function MessageBus:flush()
    local queue = self.queue
    self.queue = {}
    for _, item in ipairs(queue) do
        self:Send(item.name, table.unpack(item.args, 1, item.args.n))
    end
end
return MessageBus
