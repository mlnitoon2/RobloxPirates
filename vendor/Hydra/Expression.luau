-- Parse first, evaluate second so logical operators short-circuit.
local Expression = {}
local precedence = {
    ["or"] = 1,
    ["and"] = 2,
    ["=="] = 3,
    ["~="] = 3,
    ["<"] = 3,
    [">"] = 3,
    ["<="] = 3,
    [">="] = 3,
    [".."] = 4,
    ["+"] = 5,
    ["-"] = 5,
    ["*"] = 6,
    ["/"] = 6,
    ["%"] = 6,
    ["^"] = 8,
}

local function lex(s)
    local tokens = {}
    local i = 1
    while i <= #s do
        local c = s:sub(i, i)
        if c:match("%s") then
            i += 1
        elseif c == '"' or c == "'" then
            local quote = c
            local parts = {}
            i += 1
            while i <= #s and s:sub(i, i) ~= quote do
                c = s:sub(i, i)
                i += 1
                if c == "\\" then
                    c = s:sub(i, i)
                    i += 1
                    c = ({ n = "\n", r = "\r", t = "\t" })[c] or c
                end
                table.insert(parts, c)
            end
            assert(i <= #s, "unterminated string")
            i += 1
            table.insert(tokens, { "literal", table.concat(parts) })
        else
            local rest = s:sub(i)
            local number = rest:match("^%d+%.?%d*[eE][%+%-]?%d+")
                or rest:match("^%.%d+[eE][%+%-]?%d+")
                or rest:match("^%d+%.%d+")
                or rest:match("^%d+")
                or rest:match("^%.%d+")
            local name = rest:match("^[%a_][%w_]*")
            local pair = rest:sub(1, 2)
            if number then
                table.insert(tokens, { "literal", tonumber(number) })
                i += #number
            elseif name then
                table.insert(tokens, { "name", name })
                i += #name
            elseif precedence[pair] then
                table.insert(tokens, { "op", pair })
                i += 2
            else
                table.insert(tokens, { "op", c })
                i += 1
            end
        end
        assert(#tokens <= 2048, "expression too large")
    end
    table.insert(tokens, { "eof", "" })
    return tokens
end

function Expression.evaluate(source, env)
    if type(source) ~= "string" then
        return source
    end
    local ok, result = pcall(function()
        local tokens = lex(source)
        local at = 1
        local function peek()
            return tokens[at][2]
        end
        local function take(v)
            if tokens[at][1] ~= "literal" and peek() == v then
                at += 1
                return true
            end
            return false
        end
        local function need(v)
            assert(take(v), "expected " .. v)
        end
        local parse
        local function args()
            local a = {}
            if not take(")") then
                repeat
                    table.insert(a, parse(0))
                until not take(",")
                need(")")
            end
            return a
        end
        local function primary()
            if take("not") then
                local e = parse(7)
                return function()
                    return not e()
                end
            end
            if take("-") then
                local e = parse(7)
                return function()
                    return -e()
                end
            end
            if take("#") then
                local e = parse(7)
                return function()
                    return #e()
                end
            end
            local node
            if take("(") then
                node = parse(0)
                need(")")
            else
                local token = tokens[at]
                at += 1
                if token[1] == "literal" then
                    local v = token[2]
                    node = function()
                        return v
                    end
                elseif token[1] == "name" then
                    local name = token[2]
                    node = function()
                        if name == "true" then
                            return true
                        elseif name == "false" then
                            return false
                        elseif name == "nil" then
                            return nil
                        end
                        return env[name]
                    end
                else
                    error("expected expression")
                end
            end
            while true do
                local previous = node
                if take("[") then
                    local key = parse(0)
                    need("]")
                    node = function()
                        return previous()[key()]
                    end
                elseif take(".") then
                    local key = tokens[at]
                    assert(key[1] == "name")
                    at += 1
                    node = function()
                        return previous()[key[2]]
                    end
                elseif take(":") then
                    local method = tokens[at]
                    assert(method[1] == "name")
                    at += 1
                    need("(")
                    local a = args()
                    node = function()
                        local owner = previous()
                        local values = table.create(#a)
                        for i, e in ipairs(a) do
                            values[i] = e()
                        end
                        return owner[method[2]](owner, table.unpack(values, 1, #a))
                    end
                elseif take("(") then
                    local a = args()
                    node = function()
                        local fn = previous()
                        local values = table.create(#a)
                        for i, e in ipairs(a) do
                            values[i] = e()
                        end
                        return fn(table.unpack(values, 1, #a))
                    end
                else
                    break
                end
            end
            return node
        end
        parse = function(level)
            local node = primary()
            while tokens[at][1] ~= "literal" do
                local op = peek()
                local p = precedence[op]
                if not p or p <= level then
                    break
                end
                at += 1
                local left = node
                local right = parse((op == ".." or op == "^") and p - 1 or p)
                node = function()
                    local a = left()
                    if op == "and" then
                        if a then
                            return right()
                        else
                            return a
                        end
                    end
                    if op == "or" then
                        if a then
                            return a
                        else
                            return right()
                        end
                    end
                    local b = right()
                    if op == "+" then
                        return a + b
                    elseif op == "-" then
                        return a - b
                    elseif op == "*" then
                        return a * b
                    elseif op == "/" then
                        return a / b
                    elseif op == "%" then
                        return a % b
                    elseif op == "^" then
                        return a ^ b
                    elseif op == ".." then
                        return tostring(a) .. tostring(b)
                    elseif op == "==" then
                        return a == b
                    elseif op == "~=" then
                        return a ~= b
                    elseif op == "<" then
                        return a < b
                    elseif op == ">" then
                        return a > b
                    elseif op == "<=" then
                        return a <= b
                    else
                        return a >= b
                    end
                end
            end
            return node
        end
        local node = parse(0)
        assert(tokens[at][1] == "eof", "trailing expression")
        return node()
    end)
    if ok then
        return result
    end
    return nil, result
end
return Expression
