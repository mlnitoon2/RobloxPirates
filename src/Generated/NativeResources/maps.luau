local folder=script.Parent.mapsData
local index={["map_big_blue"]="Entry_0",["map_davey_jones_doorstep"]="Entry_1",["map_mermaids_ball"]="Entry_2",["map_nessies_palace"]="Entry_3",["map_sailers_sea"]="Entry_4"}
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
