local Expression=require(script.Parent.Expression)
local MenuScript={}
-- Only execute explicitly supported, complete lines. Never loadstring XML scripts.
-- Complex control flow is handled by native game bindings instead.
function MenuScript.run(source,env)
    local unsupported={}
    local nesting=0
    local longComment=false
    for raw in string.gmatch((source or "").."\n","([^\n]*)\n") do
        local line=raw:match("^%s*(.-)%s*$"):gsub(";%s*$","")
        if line:find("--[[",1,true) then longComment=true end
        if longComment then
            if line:find("]]",1,true) then longComment=false end
            continue
        end
        if line=="" or line:sub(1,2)=="--" then continue end
        if line:match("^if%s") or line:match("^for%s") or line:match("^while%s") or line:match("^function%s") or line:match("^local%s+function%s") or line=="repeat" or line=="do" then
            nesting+=1;table.insert(unsupported,line);continue
        end
        if nesting>0 then
            if line:match("^end%f[%W]") or line=="end" or line:match("^until%s") then nesting-=1 end
            continue
        end
        local name,rhs=line:match("^local%s+([%a_][%w_]*)%s*=%s*(.+)$")
        if not name then name,rhs=line:match("^([%a_][%w_]*)%s*=%s*(.+)$") end
        if name then
            local value,err=Expression.evaluate(rhs,env)
            if err then table.insert(unsupported,line) else env[name]=value end
        elseif line:match("^[%a_][%w_%.:%[%]\"']*%s*%(") then
            local _,err=Expression.evaluate(line,env)
            if err then table.insert(unsupported,line) end
        else table.insert(unsupported,line) end
    end
    return unsupported
end
return MenuScript
