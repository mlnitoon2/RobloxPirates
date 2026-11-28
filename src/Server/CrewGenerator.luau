local Crew = {}

function Crew.isFighter(id)
    return id == 2 or id == 4 or (id >= 6 and id <= 38 and id ~= 13 and id ~= 14)
end

function Crew.populate(c, raft, zone, tier, rng, nextId, canPlace)
    local count = math.clamp(tier, 1, 4)
    local maxWeapon = math.min(38, 8 + (zone - 1) * 4 + (tier - 1) * 3)
    local choices = {}
    for id = 6, maxWeapon do
        if
            Crew.isFighter(id)
            and c.objects[id]
            and c.footprints[id]
            and #c.footprints[id].cells > 0
        then
            table.insert(choices, id)
        end
    end
    if #choices == 0 then
        return nextId, 0
    end
    local added = 0
    for _ = 1, count do
        local id = choices[rng:NextInteger(1, #choices)]
        for _ = 1, 28 do
            local x, y = rng:NextInteger(0, 5), rng:NextInteger(0, 5)
            if canPlace(c, raft, id, x, y, false) and nextId < 2147483647 then
                table.insert(
                    raft.components,
                    {
                        user_raft_component_id = nextId,
                        component_id = id,
                        pos_x = x,
                        pos_y = y,
                        current_bp = c.objects[id].battle_points,
                        state = 0,
                        flipped = 0,
                        finish_at = 0,
                        time_remaining_secs = 0,
                    }
                )
                nextId += 1
                added += 1
                break
            end
        end
    end
    if added == 0 and c.objects[6] then
        for y = 0, 5 do
            for x = 0, 5 do
                if canPlace(c, raft, 6, x, y, false) and nextId < 2147483647 then
                    table.insert(
                        raft.components,
                        {
                            user_raft_component_id = nextId,
                            component_id = 6,
                            pos_x = x,
                            pos_y = y,
                            current_bp = c.objects[6].battle_points,
                            state = 0,
                            flipped = 0,
                            finish_at = 0,
                            time_remaining_secs = 0,
                        }
                    )
                    return nextId + 1, 1
                end
            end
        end
    end
    return nextId, added
end
return Crew
