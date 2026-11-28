local StateMachine = {}
StateMachine.__index = StateMachine

function StateMachine.new()
    return setmetatable(
        { states = {}, current = nil, pending = nil, changing = false },
        StateMachine
    )
end

function StateMachine:add(name, state)
    assert(not self.states[name], "duplicate state")
    self.states[name] = state
    return state
end

function StateMachine:change(name, ...)
    assert(self.states[name], "unknown state")
    self.pending = { name = name, args = table.pack(...) }
    if self.changing then
        return
    end
    self.changing = true
    local ok, err = pcall(function()
        local count = 0
        while self.pending do
            count += 1
            assert(count <= 32, "state transition cycle")
            local nextState = self.pending
            self.pending = nil
            local old = self.current
            if old and old.exit then
                old:exit(nextState.name)
            end
            self.current = self.states[nextState.name]
            self.name = nextState.name
            if self.current.enter then
                self.current:enter(table.unpack(nextState.args, 1, nextState.args.n))
            end
        end
    end)
    self.changing = false
    if not ok then
        self.pending = nil
        error(err, 0)
    end
end

function StateMachine:tick(dt)
    if self.current and self.current.tick then
        self.current:tick(dt)
    end
end
return StateMachine
