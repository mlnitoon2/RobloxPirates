local folder=script.Parent.nineSlicesData
local index={["xml_resources/map_9slice.xml"]="Entry_0",["xml_resources/map_bg_9slice.xml"]="Entry_1"}
local function load(entries)
    return setmetatable({}, {__index=function(t,k)
        local name=entries[k]
        if not name then return nil end
        local value=require(folder[name])
        rawset(t,k,value)
        return value
    end})
end
return load(index)
