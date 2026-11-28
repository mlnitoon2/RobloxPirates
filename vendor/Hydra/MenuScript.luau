local Expression = require(script.Parent.Expression)

local MenuScript = {}

local MAX_STEPS = 4096
local MAX_LOOP_ITERATIONS = 512
local parsedScripts = {}
local parsedCount = 0

-- Split statements only outside quotes, comments, and argument lists.

local function statements(source)
    local result, buffer = {}, {}
    local quote, depth = nil, 0
    local index = 1

    local function emit()
        local line = table.concat(buffer):match("^%s*(.-)%s*$")
        table.clear(buffer)
        if line ~= "" then
            table.insert(result, line)
        end
    end

    while index <= #source do
        local char = source:sub(index, index)
        local pair = source:sub(index, index + 1)

        if quote then
            table.insert(buffer, char)
            if char == "\\" then
                index += 1
                table.insert(buffer, source:sub(index, index))
            elseif char == quote then
                quote = nil
            end
        elseif pair == "--" then
            if source:sub(index + 2, index + 3) == "[[" then
                local finish = source:find("]]", index + 4, true)
                index = finish and finish + 1 or #source
            else
                local finish = source:find("\n", index + 2, true)
                index = finish and finish - 1 or #source
            end
        elseif char == '"' or char == "'" then
            quote = char
            table.insert(buffer, char)
        elseif char == "(" or char == "[" or char == "{" then
            depth += 1
            table.insert(buffer, char)
        elseif char == ")" or char == "]" or char == "}" then
            depth -= 1
            table.insert(buffer, char)
        elseif (char == "\n" or char == ";") and depth == 0 then
            emit()
        else
            table.insert(buffer, char)
        end

        index += 1
    end

    emit()
    -- The original scripts often put then/do on the next line.
    local merged = {}
    for _, line in result do
        local previous = merged[#merged]
        if
            previous
            and (
                (line == "then" and (previous:match("^if%s") or previous:match("^elseif%s")))
                or (line == "do" and (previous:match("^for%s") or previous:match("^while%s")))
            )
        then
            merged[#merged] ..= " " .. line
        else
            table.insert(merged, line)
        end
    end
    return merged
end

local function parse(lines)
    local index = 1
    local parseBlock

    parseBlock = function()
        local nodes = {}

        while index <= #lines do
            local line = lines[index]
            if
                line == "end"
                or line == "else"
                or line:match("^elseif%s")
                or line:match("^until%s")
            then
                break
            end
            index += 1

            local inlineCondition, inlineStatement = line:match("^if%s+(.+)%s+then%s+(.+)%s+end$")
            local condition = line:match("^if%s+(.+)%s+then$")
            local variable, bounds = line:match("^for%s+([%a_][%w_]*)%s*=%s*(.-)%s+do$")
            local names, iterator, iterable =
                line:match("^for%s+([%w_,%s]+)%s+in%s+([%a_][%w_]*)%s*%((.*)%)%s+do$")

            if inlineCondition then
                table.insert(nodes, {
                    kind = "if",
                    branches = {
                        {
                            condition = inlineCondition,
                            body = { { kind = "statement", line = inlineStatement } },
                        },
                    },
                })
            elseif condition then
                local branches = { { condition = condition, body = parseBlock() } }
                while lines[index] and lines[index]:match("^elseif%s") do
                    local nextCondition =
                        assert(lines[index]:match("^elseif%s+(.+)%s+then$"), "Invalid elseif")
                    index += 1
                    table.insert(branches, { condition = nextCondition, body = parseBlock() })
                end
                if lines[index] == "else" then
                    index += 1
                    table.insert(branches, { body = parseBlock() })
                end
                assert(lines[index] == "end", "Unclosed conditional")
                index += 1
                table.insert(nodes, { kind = "if", branches = branches })
            elseif line:match("^while%s+.+%s+do$") then
                local test = line:match("^while%s+(.+)%s+do$")
                local body = parseBlock()
                assert(lines[index] == "end", "Unclosed while")
                index += 1
                table.insert(nodes, { kind = "while", condition = test, body = body })
            elseif names and (iterator == "pairs" or iterator == "ipairs") then
                local variables = {}
                for name in names:gmatch("[%a_][%w_]*") do
                    table.insert(variables, name)
                end
                assert(#variables > 0 and #variables <= 2, "Invalid generic for variables")
                local body = parseBlock()
                assert(lines[index] == "end", "Unclosed generic loop")
                index += 1
                table.insert(
                    nodes,
                    {
                        kind = "genericFor",
                        variables = variables,
                        iterator = iterator,
                        iterable = iterable,
                        body = body,
                    }
                )
            elseif variable then
                local first, last, step = bounds:match("^(.-),%s*(.-),%s*(.+)$")
                if not first then
                    first, last = bounds:match("^(.-),%s*(.+)$")
                end
                assert(first and last, "Invalid numeric for")
                local body = parseBlock()
                assert(lines[index] == "end", "Unclosed loop")
                index += 1
                table.insert(nodes, {
                    kind = "for",
                    variable = variable,
                    first = first,
                    last = last,
                    step = step or "1",
                    body = body,
                })
            elseif line == "do" then
                local body = parseBlock()
                assert(lines[index] == "end", "Unclosed do block")
                index += 1
                table.insert(nodes, { kind = "block", body = body })
            elseif line == "repeat" then
                local body = parseBlock()
                local test =
                    assert(lines[index] and lines[index]:match("^until%s+(.+)$"), "Unclosed repeat")
                index += 1
                table.insert(nodes, { kind = "repeat", condition = test, body = body })
            elseif
                line:match("^for%s")
                or line:match("^while%s")
                or line:match("^function%s")
                or line:match("^local%s+function%s")
                or line == "do"
                or line == "repeat"
            then
                -- Skip unsupported blocks as a whole, never execute their body.
                local nesting = 1
                while index <= #lines and nesting > 0 do
                    local nextLine = lines[index]
                    index += 1
                    if
                        nextLine:match("^if%s+.+%s+then$")
                        or nextLine:match("^for%s")
                        or nextLine:match("^while%s")
                        or nextLine:match("^function%s")
                        or nextLine:match("^local%s+function%s")
                        or nextLine == "do"
                        or nextLine == "repeat"
                    then
                        nesting += 1
                    elseif nextLine == "end" or nextLine:match("^until%s") then
                        nesting -= 1
                    end
                end
                table.insert(nodes, { kind = "unsupported", line = line })
            else
                table.insert(nodes, { kind = "statement", line = line })
            end
        end

        return nodes
    end

    local nodes = parseBlock()
    assert(index > #lines, "Unexpected block terminator")
    return nodes
end

function MenuScript.run(source, environment, globals)
    local locals = {}
    local declared = {}
    local scope = setmetatable({}, {
        __index = function(_, name)
            if declared[name] then
                return locals[name]
            end
            local value = environment[name]
            if value ~= nil then
                return value
            end
            return globals and globals[name]
        end,
    })
    local blockStack = {}
    local function assign(name, value, isLocal)
        if isLocal then
            local block = blockStack[#blockStack]
            if block and block[name] == nil then
                block[name] = { declared[name], locals[name] }
            end
            declared[name] = true
        end
        if declared[name] then
            locals[name] = value
        elseif globals and environment[name] == nil then
            globals[name] = value
        else
            environment[name] = value
        end
    end
    local unsupported = {}
    local steps = 0

    local function evaluate(expression)
        local value, err = Expression.evaluate(expression, scope)
        if err then
            table.insert(unsupported, expression)
        end
        return value, err
    end

    local execute
    local function scoped(nodes, condition)
        local saved = {}
        table.insert(blockStack, saved)
        local result = execute(nodes)
        local done
        if not result and condition then
            done = evaluate(condition)
        end
        table.remove(blockStack)
        for name, old in saved do
            declared[name], locals[name] = old[1], old[2]
        end
        return result, done
    end
    execute = function(nodes)
        for _, node in nodes do
            steps += 1
            assert(steps <= MAX_STEPS, "Menu script instruction limit")

            if node.kind == "if" then
                for _, branch in node.branches do
                    if not branch.condition or evaluate(branch.condition) then
                        local control = scoped(branch.body)
                        if control then
                            return control
                        end
                        break
                    end
                end
            elseif node.kind == "block" then
                local control = scoped(node.body)
                if control then
                    return control
                end
            elseif node.kind == "repeat" then
                local iterations = 0
                repeat
                    iterations += 1
                    assert(iterations <= MAX_LOOP_ITERATIONS, "Menu loop limit")
                    local control, done = scoped(node.body, node.condition)
                    if control == "return" then
                        return control
                    end
                    if control == "break" or done then
                        break
                    end
                until false
            elseif node.kind == "while" then
                local iterations = 0
                while evaluate(node.condition) do
                    iterations += 1
                    assert(iterations <= MAX_LOOP_ITERATIONS, "Menu loop limit")
                    local control = scoped(node.body)
                    if control == "return" then
                        return control
                    end
                    if control == "break" then
                        break
                    end
                end
            elseif node.kind == "genericFor" then
                local iterable = evaluate(node.iterable)
                if type(iterable) ~= "table" then
                    table.insert(unsupported, "Invalid generic for table")
                    continue
                end
                local saved, iterations = {}, 0
                for _, name in node.variables do
                    saved[name] = { declared[name], locals[name] }
                    declared[name] = true
                end
                local iterator = node.iterator == "ipairs" and ipairs or pairs
                local returned = false
                for key, value in iterator(iterable) do
                    iterations += 1
                    assert(iterations <= MAX_LOOP_ITERATIONS, "Menu loop limit")
                    locals[node.variables[1]] = key
                    if node.variables[2] then
                        locals[node.variables[2]] = value
                    end
                    local control = scoped(node.body)
                    if control == "return" then
                        returned = true
                        break
                    end
                    if control == "break" then
                        break
                    end
                end
                for name, old in saved do
                    declared[name], locals[name] = old[1], old[2]
                end
                if returned then
                    return "return"
                end
            elseif node.kind == "for" then
                local first, last, step =
                    evaluate(node.first), evaluate(node.last), evaluate(node.step)
                if
                    type(first) ~= "number"
                    or type(last) ~= "number"
                    or type(step) ~= "number"
                    or step == 0
                    or first ~= first
                    or last ~= last
                    or step ~= step
                then
                    table.insert(unsupported, "Invalid numeric for bounds")
                    continue
                end
                local iterations = math.max(0, math.floor((last - first) / step) + 1)
                assert(iterations <= MAX_LOOP_ITERATIONS, "Menu loop limit")
                local wasDeclared, previous = declared[node.variable], locals[node.variable]
                declared[node.variable] = true
                for value = first, last, step do
                    locals[node.variable] = value
                    local control = scoped(node.body)
                    if control == "return" then
                        declared[node.variable], locals[node.variable] = wasDeclared, previous
                        return control
                    end
                    if control == "break" then
                        break
                    end
                end
                declared[node.variable], locals[node.variable] = wasDeclared, previous
            elseif node.kind == "unsupported" then
                table.insert(unsupported, node.line)
            else
                local line = node.line
                if line == "break" then
                    return "break"
                end
                if line == "return" or line:match("^return%s") then
                    return "return"
                end

                local name, expression = line:match("^local%s+([%a_][%w_]*)%s*=%s*(.+)$")
                local isLocal = name ~= nil
                if not name then
                    local declaration = line:match("^local%s+([%a_][%w_]*)%s*$")
                    if declaration then
                        assign(declaration, nil, true)
                        continue
                    end
                end
                if not name then
                    name, expression = line:match("^([%a_][%w_]*)%s*=%s*([^=].*)$")
                end

                if name then
                    local value, err = evaluate(expression)
                    if not err then
                        assign(name, value, isLocal)
                    end
                else
                    evaluate(line)
                end
            end
        end
    end

    local success, err = pcall(function()
        source = source or ""
        local nodes = parsedScripts[source]
        if not nodes then
            nodes = parse(statements(source))
            if parsedCount >= 1024 then
                table.clear(parsedScripts)
                parsedCount = 0
            end
            parsedScripts[source] = nodes
            parsedCount += 1
        end
        execute(nodes)
    end)
    if not success then
        table.insert(unsupported, tostring(err))
    end

    return unsupported
end

return MenuScript
