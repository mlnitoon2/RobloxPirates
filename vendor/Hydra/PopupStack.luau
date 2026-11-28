local MenuRedux = require(script.Parent.MenuRedux)

local PopupStack = {}
PopupStack.__index = PopupStack

function PopupStack.new(parent, resources, width, height, bindings)
    return setmetatable({
        parent = parent,
        resources = resources,
        width = width,
        height = height,
        bindings = bindings or {},
        entries = {},
        busy = false,
        pending = {},
    }, PopupStack)
end

function PopupStack:top()
    return self.entries[#self.entries]
end

function PopupStack:push(name, overrides)
    if self.destroyed or #self.entries >= 16 then
        return nil
    end
    if self.busy then
        if #self.pending < 16 then
            table.insert(self.pending, { name = name, overrides = overrides })
        end
        return nil
    end

    local path = name:match("%.xml$") and name or name .. ".xml"
    if not path:find("/", 1, true) then
        path = "menus/" .. path
    end
    local definition = self.resources:menu(path)
    if not definition then
        return nil
    end

    self.busy = true
    local previous = self:top()
    if previous then
        previous.context:showPopUp(false)
    end

    local actions = table.clone(self.bindings)
    for key, value in overrides or {} do
        actions[key] = value
    end
    actions.menuName = name
    actions.zOffset = (actions.zOffset or 0) + #self.entries * 200
    actions.onPush = function(nextName)
        self:push(nextName)
    end
    actions.onPop = function()
        self:pop()
    end
    local ok, context = pcall(
        MenuRedux.mount,
        self.parent,
        self.resources,
        definition,
        actions,
        self.width,
        self.height
    )
    if ok then
        table.insert(self.entries, { name = name, context = context })
    elseif previous then
        previous.context:showPopUp(true)
    end
    self.busy = false
    local pending = table.remove(self.pending, 1)
    if pending then
        if pending.pop then
            self:pop()
        else
            self:push(pending.name, pending.overrides)
        end
    end
    return ok and context or nil
end

function PopupStack:pop()
    if self.destroyed then
        return
    end
    if self.busy then
        if #self.pending < 16 then
            table.insert(self.pending, { pop = true })
        end
        return
    end
    self.busy = true
    local entry = table.remove(self.entries)
    if entry then
        entry.context:showPopUp(false)
        entry.context:destroy()
    end
    local previous = self:top()
    if previous then
        previous.context:showPopUp(true)
    end
    self.busy = false
    local pending = table.remove(self.pending, 1)
    if pending then
        if pending.pop then
            self:pop()
        else
            self:push(pending.name, pending.overrides)
        end
    end
end

function PopupStack:destroy()
    if self.destroyed then
        return
    end
    self.destroyed = true
    for _, entry in self.entries do
        entry.context:destroy()
    end
    table.clear(self.entries)
    table.clear(self.pending)
end

return PopupStack
