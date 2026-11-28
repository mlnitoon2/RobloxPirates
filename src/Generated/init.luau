-- Existing hand-verified data wins; the native import fills missing definitions.
local function optional(name)
    local module=script:FindFirstChild(name)
    return module and require(module) or {}
end
local imported=optional("NativeResources")

local function overlay(primary, secondary, combine)
    local result={}
    return setmetatable(result,{
        __index=function(t,key)
            local first=primary[key]
            local second=secondary[key]
            local value=combine and first and second and combine(first,second) or first or second
            if value~=nil then rawset(t,key,value) end
            return value
        end,
    })
end
return {
    alphaMasks=optional("alphaMasks"),
    atlases=overlay(optional("atlases"),imported.atlases or {},function(first,second)
        local atlas=table.clone(first)
        atlas.cells=overlay(first.cells,second.cells)
        return atlas
    end),
    images=overlay(optional("images"),imported.images or {}),
    menus=overlay(optional("menus"),imported.menus or {}),
    templates=overlay(optional("templates"),imported.templates or {}),
    animations=overlay(optional("animations"),imported.animations or {},function(first,second)
        -- Group enumeration is used by RaftRenderer when selecting animations.
        local group=table.clone(first)
        for name,comp in second do
            if group[name]==nil then
                group[name]=comp
            elseif group[name].index==nil and comp.index~=nil then
                local preserved=table.clone(group[name])
                preserved.index=comp.index
                preserved.flag=comp.flag
                group[name]=preserved
            end
        end
        return group
    end),
    particles=overlay(optional("particles"),imported.particles or {}),
    nineSlices=overlay(optional("nineSlices"),imported.nineSlices or {}),
    fonts=optional("fonts"),
    localization=optional("localization"),
    maps=overlay(optional("maps"),imported.maps or {}),
}
