-- Small, non-executing expression evaluator for Menu Redux data.
local Expression={}
function Expression.evaluate(source,env)
    if type(source)~="string" then return source end
    local at=1
    local function space() local _,e=source:find("^%s*",at);at=(e or at-1)+1 end
    local function take(s)
        space()
        if source:sub(at,at+#s-1)==s then at+=#s;return true end
        return false
    end
    local parse
    local function primary()
        space()
        if take("(") then local v=parse(0);assert(take(")"),"missing )");return v end
        if take("-") then return -primary() end
        local quote=source:sub(at,at)
        if quote=='"' or quote=="'" then
            at+=1;local result={}
            while at<=#source do
                local c=source:sub(at,at);at+=1
                if c==quote then return table.concat(result) end
                if c=="\\" then
                    c=source:sub(at,at);at+=1
                    c=({n="\n",r="\r",t="\t"})[c] or c
                end
                table.insert(result,c)
            end
            error("unterminated string")
        end
        local number=source:match("^%d+%.?%d*",at) or source:match("^%.%d+",at)
        if number then at+=#number;return tonumber(number) end
        local name=source:match("^[%a_][%w_]*",at)
        assert(name,"unsupported expression")
        at+=#name
        if name=="true" then return true elseif name=="false" then return false end
        local value=env[name]
        assert(value~=nil,"unknown name "..name)
        while true do
            space()
            if take("[") then
                local key=parse(0);assert(take("]"),"missing ]");value=value[key]
            elseif source:sub(at,at+1)~=".." and take(".") then
                local member=source:match("^[%a_][%w_]*",at);assert(member,"expected member");at+=#member;value=value[member]
            elseif take(":") then
                local method=source:match("^[%a_][%w_]*",at);assert(method,"expected method");at+=#method
                local owner=value;assert(take("("),"expected (");local args={}
                if not take(")") then repeat table.insert(args,parse(0)) until not take(",");assert(take(")"),"missing )") end
                assert(type(owner[method])=="function","unknown method")
                value=owner[method](owner,table.unpack(args))
            elseif take("(") then
                local args={}
                if not take(")") then repeat table.insert(args,parse(0)) until not take(",");assert(take(")"),"missing )") end
                value=value(table.unpack(args))
            else break end
        end
        return value
    end
    local precedence={[".."]=1,["+"]=2,["-"]=2,["*"]=3,["/"]=3,["%"]=3}
    parse=function(level)
        local value=primary()
        while true do
            space()
            local op=source:sub(at,at+1)==".." and ".." or source:sub(at,at)
            local p=precedence[op]
            if not p or p<=level then break end
            at+=#op
            local rhs=parse(op==".." and p-1 or p)
            if op==".." then value=tostring(value)..tostring(rhs)
            elseif op=="+" then value+=rhs elseif op=="-" then value-=rhs elseif op=="*" then value*=rhs
            elseif op=="/" then value/=rhs else value%=rhs end
        end
        return value
    end
    local ok,result=pcall(function() local v=parse(0);space();assert(at>#source,"trailing expression");return v end)
    if ok then return result end
    return nil,result
end
return Expression
