local folder=script.Parent.particlesData
local index={["particles/bell_hit.psi"]="Entry_0",["particles/bounce_explosion.psi"]="Entry_1",["particles/cherry_hit.psi"]="Entry_2",["particles/dust_cloud.psi"]="Entry_3",["particles/fire.psi"]="Entry_4",["particles/fireworks.psi"]="Entry_5",["particles/leaf2_explosion.psi"]="Entry_6",["particles/leaf_explosion.psi"]="Entry_7",["particles/lightgreen_explosion.psi"]="Entry_8",["particles/magnet.psi"]="Entry_9",["particles/monster_hit.psi"]="Entry_10",["particles/pear_hit.psi"]="Entry_11",["particles/puff.psi"]="Entry_12",["particles/raft_item_fire.psi"]="Entry_13",["particles/raft_item_smoke.psi"]="Entry_14",["particles/red_explosion.psi"]="Entry_15",["particles/spring_cloud_left.psi"]="Entry_16",["particles/spring_cloud_right.psi"]="Entry_17",["particles/spring_cloud_up.psi"]="Entry_18",["particles/star_explosion.psi"]="Entry_19",["particles/thing_land.psi"]="Entry_20",["particles/white_explosion.psi"]="Entry_21",["particles/wmellon_hit.psi"]="Entry_22"}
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
