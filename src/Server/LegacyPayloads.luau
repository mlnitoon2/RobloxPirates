local LegacyPayloads = {}

function LegacyPayloads.materialChanges(before, after)
    local rows = {}
    for key, amount in after.materials do
        local delta = amount - (before.materials[key] or 0)
        if delta ~= 0 then
            table.insert(rows, { material = tonumber(key), amount = delta })
        end
    end
    for key, amount in before.materials do
        if after.materials[key] == nil and amount ~= 0 then
            table.insert(rows, { material = tonumber(key), amount = -amount })
        end
    end
    table.sort(rows, function(left, right)
        return left.material < right.material
    end)
    return rows
end

function LegacyPayloads.diveInfo(profile, zone, parentId, objectId, now)
    local found = false
    for _, raft in profile.rafts do
        if raft.user_raft_id ~= parentId or raft.state ~= 0 then
            continue
        end
        for _, component in raft.components do
            if
                component.user_raft_component_id == objectId
                and component.component_id == 3
                and component.state == 0
            then
                found = true
                break
            end
        end
    end
    if not found or not zone then
        return nil
    end
    local finish = profile.active_dives[tostring(parentId) .. ":" .. tostring(objectId)]
    return {
        parent_id = parentId,
        object_id = objectId,
        state = finish and 3 or 0,
        loot_level = zone.loot_level,
        depth = 1,
        max_depth = zone.max_depth,
        material_rich_zone = zone.material_rich_zone,
        time_remaining_secs = finish and math.max(0, math.ceil(finish - now)) or 0,
        time_total_secs = 8,
    }
end

function LegacyPayloads.purchase(before, after, success)
    local blueprintId = 0
    if success then
        for _, id in after.blueprints do
            if not table.find(before.blueprints, id) then
                blueprintId = id
                break
            end
        end
    end
    return {
        result = success,
        blueprint_id = blueprintId,
        map_id = 0,
        daring_id = 0,
        map_moves = success and math.max(0, after.world.actions - before.world.actions) or 0,
        facebook = 0,
        twitter = 0,
        rate_game = 0,
        mailing_list = 0,
        tell_a_friend = 0,
        unclaimed_purchases = false,
        silent = true,
    },
        success and LegacyPayloads.materialChanges(before, after) or {}
end

return LegacyPayloads
