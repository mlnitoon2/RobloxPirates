local Expression = require(script.Parent.Expression)
local MenuScript = {}
-- Interpret the bounded statement subset, not arbitrary Lua bytecode.

function MenuScript.run(source, env)
    local unsupported = {}
    local stack = {}
    local longComment = false
    local function active()
        return #stack == 0 or stack[#stack].active
    end
    local function condition(expr, line)
        local value, err = Expression.evaluate(expr, env)
        if err then
            table.insert(unsupported, line)
            return false
        end
        return not not value
    end
    local function statement(line)
        local name, rhs = line:match("^local%s+([%a_][%w_]*)%s*=%s*(.+)$")
        if not name then
            name, rhs = line:match("^([%a_][%w_]*)%s*=%s*(.+)$")
        end
        if name then
            local value, err = Expression.evaluate(rhs, env)
            if err then
                table.insert(unsupported, line)
            else
                env[name] = value
            end
        elseif line:match("^return%f[%W]") or line == "return" then
            return false
        else
            local _, err = Expression.evaluate(line, env)
            if err then
                table.insert(unsupported, line)
            end
        end
        return true
    end
    for raw in string.gmatch((source or "") .. "\n", "([^\n]*)\n") do
        local line = raw:match("^%s*(.-)%s*$"):gsub(";%s*$", "")
        if line:find("--[[", 1, true) then
            longComment = true
        end
        if longComment then
            if line:find("]]", 1, true) then
                longComment = false
            end
            continue
        end
        if line == "" or line:sub(1, 2) == "--" then
            continue
        end
        local expr, inline = line:match("^if%s+(.+)%s+then%s+(.+)%s+end$")
        if expr then
            if active() and condition(expr, line) then
                if not statement(inline) then
                    break
                end
            end
            continue
        end
        expr = line:match("^if%s+(.+)%s+then$")
        if expr then
            local parent = active()
            local yes = parent and condition(expr, line)
            table.insert(stack, { kind = "if", parent = parent, active = yes, taken = yes })
            continue
        end
        expr = line:match("^elseif%s+(.+)%s+then$")
        if expr then
            local state = stack[#stack]
            if state and state.kind == "if" then
                state.active = state.parent and not state.taken and condition(expr, line)
                state.taken = state.taken or state.active
            else
                table.insert(unsupported, line)
            end
            continue
        end
        if line == "else" then
            local state = stack[#stack]
            if state and state.kind == "if" then
                state.active = state.parent and not state.taken
                state.taken = true
            else
                table.insert(unsupported, line)
            end
            continue
        end
        if line == "end" or line:match("^until%s") then
            if #stack > 0 then
                table.remove(stack)
            else
                table.insert(unsupported, line)
            end
            continue
        end
        if
            line:match("^for%s")
            or line:match("^while%s")
            or line:match("^function%s")
            or line:match("^local%s+function%s")
            or line == "repeat"
            or line == "do"
        then
            table.insert(stack, { kind = "unsupported", active = false })
            table.insert(unsupported, line)
            continue
        end
        if active() and not statement(line) then
            break
        end
    end
    if #stack > 0 then
        table.insert(unsupported, "unclosed block")
    end
    return unsupported
end
return MenuScript
