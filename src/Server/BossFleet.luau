local Rules = if script then require(script.Parent.Rules) else require("./Rules")
local BossFleet = {}
function BossFleet.build(catalogue, config, whole)
    local fleet = {}
    local nextId = 2000
    local count = config.Rafts + (whole and 1 or 0)
    for i = 1, count do
        local raft = {
            user_raft_id = i,
            raft_id = 5,
            pos_x = (i - 1) % 3,
            pos_y = math.floor((i - 1) / 3),
            current_bp = catalogue.objects[5].battle_points,
            state = 0,
            components = {},
        }
        -- Pack a curated mix of actual weapons through the regular placement
        -- validator. Every boss section has at least one operational fighter.
        for j = 1, math.min(5, #config.Weapons) do
            local id = config.Weapons[(j + i - 2) % #config.Weapons + 1]
            if catalogue.objects[id] then
                local placed = false
                for y = 0, 5 do
                    for x = 0, 5 do
                        if Rules.canPlace(catalogue, raft, id, x, y, false) then
                            nextId += 1
                            table.insert(
                                raft.components,
                                {
                                    user_raft_component_id = nextId,
                                    component_id = id,
                                    pos_x = x,
                                    pos_y = y,
                                    current_bp = catalogue.objects[id].battle_points,
                                    state = 0,
                                    flipped = 0,
                                }
                            )
                            placed = true
                            break
                        end
                    end
                    if placed then
                        break
                    end
                end
            end
        end
        if #raft.components == 0 then
            nextId += 1
            table.insert(
                raft.components,
                {
                    user_raft_component_id = nextId,
                    component_id = 6,
                    pos_x = 2,
                    pos_y = 2,
                    current_bp = catalogue.objects[6].battle_points,
                    state = 0,
                    flipped = 0,
                }
            )
        end
        table.insert(fleet, raft)
    end
    return fleet
end

return BossFleet
