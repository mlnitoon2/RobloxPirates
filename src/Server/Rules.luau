local DivingGame = if script
    then require(game:GetService("ReplicatedStorage").Pirates.DivingGame)
    else require("../Pirates/DivingGame")
local Codes = if script then require(script.Parent.Codes) else require("./Codes")
local Crew = if script then require(script.Parent.CrewGenerator) else require("./CrewGenerator")
-- Pure domain logic adapted from RaftPrivate's construction, world and tutorial modules.
local Rules = {}
local MAX_BALANCE = 2147483647

local function integer(v, low, high)
    return type(v) == "number" and v == v and v >= low and v <= high and v % 1 == 0
end

local function index(rows, key)
    local result = {}
    for _, row in ipairs(rows) do
        result[row[key]] = row
    end
    return result
end

function Rules.catalogue(data)
    local result = {
        objects = index(data.grid_objects, "object_id"),
        blueprints = index(data.blueprints, "blueprint_id"),
        store = index(data.store_items, "item_name"),
        zones = index(data.zones, "id"),
        materials = index(data.materials, "material_id"),
        discoveries = index(data.discoveries, "id"),
        quests = data.quests,
        maps = data.map_collision,
        footprints = {},
    }
    for id, row in pairs(result.objects) do
        local kind, body = row.data_string:match("^(%d+);([^;]+)")
        local words = string.split(body or "", " ")
        local cells = {}
        for i = 4, #words do
            local x, y = words[i]:match("^(%-?%d+),(%-?%d+)$")
            if x then
                table.insert(cells, { tonumber(x), tonumber(y) })
            end
        end
        result.footprints[id] = {
            kind = tonumber(kind),
            cells = cells,
            asset = words[1],
            offsetX = tonumber(words[2]),
            offsetY = tonumber(words[3]),
        }
    end
    return result
end

local function findRaft(data, id)
    for i, raft in ipairs(data.rafts) do
        if raft.user_raft_id == id then
            return raft, i
        end
    end
end

local function findObject(data, parent, id)
    if parent == 0 then
        return findRaft(data, id)
    end
    local raft = findRaft(data, parent)
    if raft then
        for i, part in ipairs(raft.components) do
            if part.user_raft_component_id == id then
                return part, i, raft
            end
        end
    end
end

local function balance(data, id)
    return data.materials[tostring(id)] or 0
end

local function change(data, id, amount)
    local n = balance(data, id) + amount
    if n < 0 or n > MAX_BALANCE then
        return false
    end
    data.materials[tostring(id)] = n
    return true
end

function Rules.applyVIPDaily(data, now)
    local day = math.floor(now / 86400)
    if not (data.perks and data.perks.vip) or (data.vip_daily_day or -1) >= day then
        return false
    end
    if balance(data, 12) > MAX_BALANCE - 3 then
        return false
    end
    change(data, 12, 3)
    data.vip_daily_day = day
    return true
end

local function rewardQuest(data, q)
    for id, amount in pairs(q.rewards or {}) do
        local material = tonumber(id)
        if material and integer(amount, 0, MAX_BALANCE) then
            if material == 4 and data.perks and data.perks.vip then
                amount = math.floor(amount * 1.25)
            end
            change(data, material, math.min(amount, MAX_BALANCE - balance(data, material)))
        end
    end
end

local function advanceQuest(data, c, event, questId)
    local q = c.quests[data.quest_index + 1]
    if q and (q.quest_type_id == 1 or q.quest_type_id == nil) then
        if event == "read" then
            if questId ~= q.id then
                return
            end
            data.quest_unread = false
        end
        if q.event == event then
            rewardQuest(data, q)
            data.quest_index += 1
            local nextQuest = c.quests[data.quest_index + 1]
            data.quest_unread = nextQuest ~= nil
                and (nextQuest.quest_type_id == 1 or nextQuest.quest_type_id == nil)
        end
        return
    end
    data.quest_completed = data.quest_completed or {}
    data.quest_progress = data.quest_progress or {}
    for _, quest in c.quests do
        local key = tostring(quest.id)
        if
            quest.quest_type_id ~= 1
            and quest.quest_type_id ~= nil
            and not data.quest_completed[key]
            and quest.event == event
        then
            local count = math.min(quest.target or 1, (data.quest_progress[key] or 0) + 1)
            data.quest_progress[key] = count
            -- Completion unlocks a claim. Existing completed entries already
            -- received their rewards and remain marked as claimed.
        end
    end
end
Rules.advanceQuest = advanceQuest

local function footprint(c, id, x, y, flip)
    local f = c.footprints[id]
    local cells = {}
    for _, point in ipairs(f and f.cells or {}) do
        local a, b = point[1], point[2]
        table.insert(cells, { x + (flip and b or a), y + (flip and a or b) })
    end
    return cells
end

local function canPlace(c, raft, id, x, y, flip, ignore)
    if not raft or raft.state ~= 0 or not integer(x, 0, 5) or not integer(y, 0, 5) then
        return false
    end
    local base = c.footprints[raft.raft_id]
    if base and base.asset == "gfx/rafts/raft_core_water.png" then
        return false
    end
    local cells = footprint(c, id, x, y, flip)
    if #cells == 0 then
        return false
    end
    local occupied = {}
    for _, p in ipairs(raft.components) do
        if p ~= ignore then
            for _, v in ipairs(footprint(c, p.component_id, p.pos_x, p.pos_y, p.flipped == 1)) do
                occupied[v[1] .. ":" .. v[2]] = true
            end
        end
    end
    for _, v in ipairs(cells) do
        if not integer(v[1], 0, 5) or not integer(v[2], 0, 5) or occupied[v[1] .. ":" .. v[2]] then
            return false
        end
    end
    return true
end

Rules.canPlace = canPlace

local function regen(world, now)
    if world.regen_at <= 0 or world.actions >= 100 then
        world.regen_at = now
        return
    end
    local n = math.max(0, math.floor((now - world.regen_at) / 60))
    world.actions = math.min(100, world.actions + n)
    world.regen_at = world.actions == 100 and now or world.regen_at + n * 60
end

local function tile(map, x, y)
    local tx = math.clamp(math.floor((x + 100) * map.width / 200), 0, map.width - 1)
    local ty = math.clamp(math.floor((y + 100) * map.height / 200), 0, map.height - 1)
    return ty * map.width + tx
end

local function travel(data, c, id)
    local z, m = c.zones[id], c.maps[tostring(id)]
    if not z or not m then
        return false
    end
    local w = data.world
    w.zone = id
    w.x = math.round(z.defaultpos_safe_x * 200 / (m.width * m.tilewidth) - 100)
    w.y = math.round(z.defaultpos_safe_y * 200 / (m.height * m.tileheight) - 100)
    w.safe = table.find(m.safe, tile(m, w.x, w.y)) ~= nil
    return true
end

function Rules.updateDaring(data, c, now)
    local reason = data.world.safe and "safe" or ""
    local points = 0
    for _, raft in data.rafts do
        local def = c.objects[raft.raft_id]
        if raft.state == 2 or (raft.state == 0 and def and raft.current_bp < def.battle_points) then
            if reason == "" then
                reason = "damage"
            end
        end
        if raft.state == 0 then
            points += raft.current_bp
        end
        for _, part in raft.components do
            local partDef = c.objects[part.component_id]
            if
                part.state == 2
                or (part.state == 0 and partDef and part.current_bp < partDef.battle_points)
            then
                if reason == "" then
                    reason = "damage"
                end
            end
            if part.state == 0 then
                points += part.current_bp
            end
        end
    end
    local zone = c.zones[data.world.zone]
    if
        zone
        and (
            points < (zone.zone_min_bp or 0)
            or points > (zone.zone_max_bp or MAX_BALANCE)
            or ((zone.daringLimit or 0) > 0 and data.daring_level >= zone.daringLimit)
        )
    then
        if reason == "" then
            reason = "zone"
        end
    end
    local locked = reason ~= ""
    data.daring_lock_reason = reason
    local remaining = data.daring_remaining
    if data.daring_paused == false then
        remaining = math.max(0, (data.daring_finish or now) - now)
    elseif remaining == nil then
        remaining = 60
    end
    data.daring_remaining = remaining
    data.daring_paused = locked
    data.daring_finish = locked and 0 or now + remaining
end

function Rules.initialize(data, c, now, displayName)
    data.display_name = displayName
    data.quest_completed = data.quest_completed or {}
    data.quest_progress = data.quest_progress or {}
    -- Migrate only the original ten sequential tutorial quests. Old filler
    -- quests have been replaced; no historical reward is paid again.
    if data.quest_index > 10 then
        data.quest_index = 10
    end
    data.settings = data.settings or { music = 100, sfx = 100 }
    if data.world.regen_at == 0 then
        travel(data, c, 1)
    end
    regen(data.world, now)
    Rules.updateDaring(data, c, now)
end

local function diveKey(parent, id)
    return tostring(parent) .. ":" .. tostring(id)
end

local function success(extra)
    return true, extra or {}
end

local function fail(message)
    return false, message
end

-- Native BuildModeState::CheckForHoles walks cardinal neighbors from the core.

local function canRemoveRaft(data, removed)
    local core
    for _, raft in data.rafts do
        if raft.raft_id == 1 then
            core = raft
            break
        end
    end
    if not core or core == removed then
        return false
    end
    local queue = { core }
    local seen = { [core] = true }
    local index = 1
    while index <= #queue do
        local current = queue[index]
        index += 1
        for _, raft in data.rafts do
            if
                raft ~= removed
                and not seen[raft]
                and math.abs(current.pos_x - raft.pos_x)
                        + math.abs(current.pos_y - raft.pos_y)
                    == 1
            then
                seen[raft] = true
                table.insert(queue, raft)
            end
        end
    end
    for _, raft in data.rafts do
        if raft ~= removed and not seen[raft] then
            return false
        end
    end
    return true
end

function Rules.apply(data, c, cmd, p, now)
    local parent, id = p.parent_id, p.object_id
    if cmd == "redeem_code" then
        if type(p.code) ~= "string" or #p.code > 64 then
            return fail("Invalid code")
        end
        local key = string.upper(string.match(p.code, "^%s*(.-)%s*$") or "")
        local grants = Codes[key]
        if not grants then
            return fail("Unknown code")
        end
        data.redeemed_codes = data.redeemed_codes or {}
        if data.redeemed_codes[key] then
            return fail("Code already redeemed")
        end
        for id, amount in grants do
            if balance(data, tonumber(id)) > MAX_BALANCE - amount then
                return fail("Inventory full")
            end
        end
        for id, amount in grants do
            change(data, tonumber(id), amount)
        end
        data.redeemed_codes[key] = true
        return success({ materials = grants })
    elseif cmd == "gs_settings" then
        if not integer(p.music, 0, 100) or not integer(p.sfx, 0, 100) then
            return fail("Invalid settings")
        end
        data.settings = { music = p.music, sfx = p.sfx }
        return success()
    elseif cmd == "admin_cheat" then
        if p.type == "get_lots_of_stuff" then
            for id in c.materials do
                data.materials[tostring(id)] = 99999
            end
            return success()
        elseif p.type == "clear_quests" then
            data.quest_index = 0
            data.quest_unread = true
            data.quest_completed = {}
            data.quest_progress = {}
            return success()
        elseif p.type == "all_blueprints" then
            return Rules.apply(data, c, "admin_blueprints", { unlock = true }, now)
        elseif p.type == "fast_build" then
            return Rules.apply(data, c, "admin_finish", {}, now)
        elseif p.type == "repair_all" then
            return Rules.apply(data, c, "admin_repair", {}, now)
        elseif p.type == "loaded_dice" or p.type == "unloaded_dice" then
            data.loaded_dice = p.type == "loaded_dice"
            return success()
        elseif p.type == "fill_fighters_realistic" then
            local rng = Random.new()
            local added = 0
            for _, raft in data.rafts do
                for i = #raft.components, 1, -1 do
                    if Crew.isFighter(raft.components[i].component_id) then
                        table.remove(raft.components, i)
                    end
                end
                if raft.state == 0 and raft.raft_id ~= 1 and raft.raft_id ~= 41 then
                    local n
                    data.next_object_id, n = Crew.populate(
                        c,
                        raft,
                        data.world.zone,
                        rng:NextInteger(1, 4),
                        rng,
                        data.next_object_id,
                        canPlace
                    )
                    added += n
                end
            end
            return success({ added = added })
        elseif p.type == "fill_fighters" then
            local large, small = {}, {}
            for id = 2, 38 do
                local def, f = c.objects[id], c.footprints[id]
                if id ~= 3 and id ~= 5 and id ~= 13 and id ~= 14 and def and f and f.kind == 1 then
                    if #f.cells > 1 then
                        table.insert(large, id)
                    elseif #f.cells == 1 and f.cells[1][1] == 0 and f.cells[1][2] == 0 then
                        table.insert(small, id)
                    end
                end
            end
            if #small == 0 then
                return fail("No fighters available")
            end
            local added = 0
            local function place(raft, id, x, y, flip)
                if data.next_object_id >= MAX_BALANCE or not canPlace(c, raft, id, x, y, flip) then
                    return false
                end
                table.insert(raft.components, {
                    user_raft_component_id = data.next_object_id,
                    component_id = id,
                    pos_x = x,
                    pos_y = y,
                    current_bp = c.objects[id].battle_points,
                    state = 0,
                    flipped = flip and 1 or 0,
                    finish_at = 0,
                    time_remaining_secs = 0,
                })
                data.next_object_id += 1
                added += 1
                return true
            end
            for _, raft in data.rafts do
                if raft.state == 0 and raft.raft_id ~= 1 and raft.raft_id ~= 41 then
                    -- Reserve some cells for large weapons, then fill all remaining
                    -- holes with single-cell fighters. Rotate variety per deck.
                    local start = added
                    for j = 1, math.min(5, #large) do
                        local id = large[(start + j - 1) % #large + 1]
                        local placed = false
                        for y = 0, 5 do
                            for x = 0, 5 do
                                if place(raft, id, x, y, false) or place(raft, id, x, y, true) then
                                    placed = true
                                    break
                                end
                            end
                            if placed then
                                break
                            end
                        end
                    end
                    for y = 0, 5 do
                        for x = 0, 5 do
                            place(raft, small[added % #small + 1], x, y, false)
                        end
                    end
                end
            end
            return success({ added = added })
        elseif p.type == "attack_me" then
            -- Local development damage test, never modifies another player's data.
            for _, raft in data.rafts do
                if raft.state == 0 then
                    raft.current_bp = math.max(1, math.floor(raft.current_bp * 0.75))
                end
                for _, part in raft.components do
                    if part.state == 0 then
                        part.current_bp = math.max(1, math.floor(part.current_bp * 0.75))
                    end
                end
            end
            return success()
        elseif p.type == "ping_sonar" then
            return success()
        elseif p.type == "log_out" then
            return success()
        end
        return fail("Unknown cheat")
    elseif cmd == "admin_material" then
        if
            not integer(p.material_id, 1, 12)
            or not c.materials[p.material_id]
            or not integer(p.amount, 0, MAX_BALANCE)
        then
            return fail("Invalid material")
        end
        data.materials[tostring(p.material_id)] = p.amount
        return success()
    elseif cmd == "admin_blueprints" then
        data.blueprints = {}
        if p.unlock then
            for key, blueprint in c.blueprints do
                if blueprint.depricated == 0 then
                    table.insert(data.blueprints, key)
                end
            end
            table.sort(data.blueprints)
        end
        return success()
    elseif cmd == "admin_finish" then
        for _, raft in data.rafts do
            for _, object in raft.components do
                if object.state == 1 then
                    object.state = 0
                    object.finish_at = 0
                    object.time_remaining_secs = 0
                end
            end
            if raft.state == 1 then
                raft.state = 0
                raft.finish_at = 0
            end
        end
        for key in data.active_dives do
            data.active_dives[key] = now
        end
        return success()
    elseif cmd == "admin_repair" then
        for _, raft in data.rafts do
            local def = c.objects[raft.raft_id]
            if def and raft.state ~= 1 then
                raft.current_bp = def.battle_points
                raft.state = 0
            end
            for _, object in raft.components do
                local part = c.objects[object.component_id]
                if part and object.state ~= 1 then
                    object.current_bp = part.battle_points
                    object.state = 0
                end
            end
        end
        return success()
    elseif cmd == "gs_buy_build_materials" then
        local bp = c.blueprints[p.blueprint_id]
        if not bp or bp.depricated ~= 0 or not table.find(data.blueprints, p.blueprint_id) then
            return fail("Blueprint unavailable")
        end
        local requirements = {}
        for i = 1, 4 do
            local id, n = bp["material_" .. i], bp["material_" .. i .. "_amount"]
            if id and id > 0 and n and n > 0 then
                requirements[id] = (requirements[id] or 0) + n
            end
        end
        local missing, cost = {}, 0
        for id, n in requirements do
            if id ~= 4 then
                local deficit = math.max(0, n - balance(data, id))
                local mat = c.materials[id]
                if not mat or not integer(mat.gold_cost, 0, MAX_BALANCE) then
                    return fail("Material unavailable")
                end
                if deficit > 0 then
                    missing[id] = deficit
                    cost += deficit * mat.gold_cost
                end
            end
        end
        if not next(missing) then
            return fail("No materials needed")
        end
        if balance(data, 4) < cost + (requirements[4] or 0) then
            return fail("Not enough gold")
        end
        change(data, 4, -cost)
        for id, n in missing do
            change(data, id, n)
        end
        return success({ gold_cost = cost })
    elseif cmd == "gs_build_add" then
        if not integer(parent, 0, MAX_BALANCE) or not integer(id, 1, MAX_BALANCE) then
            return fail("Invalid object")
        end
        local def, fp = c.objects[id], c.footprints[id]
        if not def or not fp or fp.kind ~= (parent == 0 and 0 or 1) then
            return fail("Invalid object type")
        end
        local bp
        for _, owned in ipairs(data.blueprints) do
            local row = c.blueprints[owned]
            if row and row.object_id == id and row.depricated == 0 then
                bp = row
                break
            end
        end
        if not bp then
            return fail("Blueprint not owned")
        end
        local x, y = p.pos_x, p.pos_y
        if not integer(x, -32, 32) or not integer(y, -32, 32) then
            return fail("Invalid position")
        end
        local raft = findRaft(data, parent)
        if parent ~= 0 then
            if not canPlace(c, raft, id, x, y, false) then
                return fail("Construction rejected")
            end
        else
            local adjacent = false
            for _, r in ipairs(data.rafts) do
                if r.pos_x == x and r.pos_y == y then
                    return fail("Position occupied")
                end
                if r.state == 0 and math.abs(r.pos_x - x) + math.abs(r.pos_y - y) == 1 then
                    adjacent = true
                end
            end
            if #data.rafts >= 100 or not adjacent then
                return fail("Construction rejected")
            end
        end
        local costs = {}
        for i = 1, 4 do
            local k = bp["material_" .. i]
            local n = bp["material_" .. i .. "_amount"]
            if k and k > 0 and n and n > 0 then
                costs[k] = (costs[k] or 0) + n
            end
        end
        for k, n in pairs(costs) do
            if balance(data, k) < n then
                return fail("Insufficient materials")
            end
        end
        if data.next_object_id >= MAX_BALANCE then
            return fail("Object limit")
        end
        for k, n in pairs(costs) do
            change(data, k, -n)
        end
        local uid = data.next_object_id
        data.next_object_id += 1
        local seconds = math.max(0, bp.build_seconds or 0)
        if parent ~= 0 then
            table.insert(raft.components, {
                user_raft_component_id = uid,
                component_id = id,
                current_bp = def.battle_points,
                flipped = 0,
                time_remaining_secs = seconds,
                state = seconds > 0 and 1 or 0,
                pos_x = x,
                pos_y = y,
                finish_at = seconds > 0 and now + seconds or 0,
            })
        else
            table.insert(data.rafts, {
                user_raft_id = uid,
                raft_id = id,
                pos_x = x,
                pos_y = y,
                current_bp = def.battle_points,
                state = seconds > 0 and 1 or 0,
                components = {},
                finish_at = seconds > 0 and now + seconds or 0,
            })
        end
        advanceQuest(data, c, parent ~= 0 and "build_component" or "build_raft")
        return success({ object_id = uid })
    elseif
        cmd == "gs_build_remove"
        or cmd == "gs_salvage"
        or cmd == "gs_build_update"
        or cmd == "gs_build_repair"
        or cmd == "gs_build_complete"
        or cmd == "gs_use_clock"
    then
        if not integer(parent, 0, MAX_BALANCE) or not integer(id, 1, MAX_BALANCE) then
            return fail("Invalid object")
        end
        local obj, i, raft = findObject(data, parent, id)
        if not obj then
            return fail("Object not found")
        end
        if cmd == "gs_build_remove" or cmd == "gs_salvage" then
            if cmd == "gs_salvage" and obj.state ~= 2 then
                return fail("Object is not destroyed")
            end
            if parent == 0 then
                if id == 1 or id == 2 or obj.raft_id == 1 then
                    return fail("Cannot remove starter raft")
                end
                if not canRemoveRaft(data, obj) then
                    return fail("Removal would disconnect the fleet")
                end
                table.remove(data.rafts, i)
                for _, part in ipairs(obj.components) do
                    data.active_dives[diveKey(id, part.user_raft_component_id)] = nil
                    if data.dive_sessions then
                        data.dive_sessions[tostring(part.user_raft_component_id)] = nil
                    end
                    if data.dive_multipliers then
                        data.dive_multipliers[tostring(part.user_raft_component_id)] = nil
                    end
                end
            else
                table.remove(raft.components, i)
                data.active_dives[diveKey(parent, id)] = nil
                if data.dive_sessions then
                    data.dive_sessions[tostring(id)] = nil
                end
                if data.dive_multipliers then
                    data.dive_multipliers[tostring(id)] = nil
                end
            end
        elseif cmd == "gs_build_update" then
            if parent == 0 or not integer(p.new_parent_id, 1, MAX_BALANCE) then
                return fail("Invalid parent")
            end
            if
                p.flipped ~= nil
                and p.flipped ~= 0
                and p.flipped ~= 1
                and type(p.flipped) ~= "boolean"
            then
                return fail("Invalid flip")
            end
            if obj.state ~= 0 then
                return fail("Component unavailable")
            end
            local target = findRaft(data, p.new_parent_id)
            local flip = p.flipped == nil and obj.flipped == 1
                or p.flipped == 1
                or p.flipped == true
            if not canPlace(c, target, obj.component_id, p.pos_x, p.pos_y, flip, obj) then
                return fail("Invalid placement")
            end
            local moved = parent ~= p.new_parent_id or obj.pos_x ~= p.pos_x or obj.pos_y ~= p.pos_y
            local flipped = (obj.flipped == 1) ~= flip
            table.remove(raft.components, i)
            obj.pos_x, obj.pos_y, obj.flipped = p.pos_x, p.pos_y, flip and 1 or 0
            if moved then
                advanceQuest(data, c, "move_component")
            end
            if flipped then
                advanceQuest(data, c, "flip_component")
            end
            table.insert(target.components, obj)
            local old = diveKey(parent, id)
            if data.active_dives[old] then
                data.active_dives[diveKey(p.new_parent_id, id)] = data.active_dives[old]
                data.active_dives[old] = nil
            end
        elseif cmd == "gs_build_repair" then
            local def = c.objects[obj.component_id or obj.raft_id]
            if not def then
                return fail("Missing definition")
            end
            if (obj.finish_at or 0) > 0 then
                return fail("Construction in progress")
            end
            local children = {}
            if p.repair_all == true or p.repair_all == 1 then
                if parent ~= 0 then
                    return fail("Repair all requires a raft")
                end
                for _, part in obj.components do
                    local partDefinition = c.objects[part.component_id]
                    if
                        partDefinition
                        and part.state ~= 1
                        and (part.finish_at or 0) <= 0
                        and (part.current_bp < partDefinition.battle_points or part.state == 2)
                    then
                        part.current_bp = partDefinition.battle_points
                        part.state = 0
                        table.insert(children, {
                            user_raft_component_id = part.user_raft_component_id,
                            battle_points = part.current_bp,
                            current_bp = part.current_bp,
                            state = 0,
                        })
                    end
                end
            elseif obj.current_bp >= def.battle_points and obj.state == 0 then
                return fail("Object already repaired")
            end
            local repaired = obj.current_bp < def.battle_points or obj.state == 2 or #children > 0
            obj.current_bp = def.battle_points
            obj.state = 0
            if repaired then
                advanceQuest(data, c, "repair_component")
            end
            return success({ children = children })
        else
            if (obj.finish_at or 0) <= 0 then
                return fail("No construction in progress")
            end
            if cmd == "gs_use_clock" and now < obj.finish_at then
                if not change(data, 9, -1) then
                    return fail("No Fast Clocks")
                end
                advanceQuest(data, c, "use_clock")
            elseif now < obj.finish_at then
                return fail("Construction not ready")
            end
            obj.finish_at = 0
            obj.time_remaining_secs = 0
            obj.state = 0
            advanceQuest(data, c, "finish_construction")
        end
        return success()
    elseif cmd == "dive_start" or cmd == "dive_collect" then
        if not integer(parent, 1, MAX_BALANCE) or not integer(id, 1, MAX_BALANCE) then
            return fail("Invalid diving unit")
        end
        local unit, _, parentRaft = findObject(data, parent, id)
        if
            not unit
            or not parentRaft
            or parentRaft.state ~= 0
            or unit.component_id ~= 3
            or unit.state ~= 0
        then
            return fail("Diving unit not found")
        end
        local key = diveKey(parent, id)
        if cmd == "dive_start" then
            if not data.active_dives[key] then
                data.dive_multipliers = data.dive_multipliers or {}
                local multiplier = data.perks and data.perks.double_dive and 2 or 1
                data.dive_multipliers[tostring(id)] = multiplier
                data.dive_sessions = data.dive_sessions or {}
                local seed = if script
                    then Random.new():NextInteger(1, 2147483646)
                    else (now % 2147483646) + 1
                local lootSeed = if script
                    then Random.new():NextInteger(1, 2147483646)
                    else seed + 37
                data.dive_sessions[tostring(id)] =
                    { seed = seed, lootSeed = lootSeed, started = now, duration = 20 * multiplier }
                data.active_dives[key] = now + 20 * multiplier
                advanceQuest(data, c, "dive_start")
            end
            return success({
                finish_at = data.active_dives[key],
                duration = 20 * ((data.dive_multipliers or {})[tostring(id)] or 1),
                seed = ((data.dive_sessions or {})[tostring(id)] or {}).seed,
            })
        end
        local finish = data.active_dives[key]
        if not finish then
            return fail("No active dive")
        end
        local session = (data.dive_sessions or {})[tostring(id)]
        local multiplier = (data.dive_multipliers or {})[tostring(id)] or 1
        local gears = 0
        if p.trace ~= nil then
            if not session or type(p.trace) ~= "string" then
                return fail("Dive session unavailable")
            end
            -- Wall-clock bound prevents submitting future gameplay immediately.
            if #p.trace > math.max(0, now - session.started + 1) * 30 then
                return fail("Dive is not ready to collect")
            end
            gears = DivingGame.replay(session.seed, session.duration, p.trace)
            if gears == nil then
                return fail("Invalid dive replay")
            end
        elseif now < finish then
            return fail("Dive is not ready to collect")
        end
        -- Older or abandoned dives have no verifiable gear input.
        local grants = DivingGame.rewards(
            gears,
            session and session.lootSeed or 1,
            multiplier,
            data.perks and data.perks.vip
        )
        for k, amount in grants do
            if balance(data, tonumber(k)) > MAX_BALANCE - amount then
                return fail("Inventory full")
            end
        end
        data.active_dives[key] = nil
        if data.dive_sessions then
            data.dive_sessions[tostring(id)] = nil
        end
        if data.dive_multipliers then
            data.dive_multipliers[tostring(id)] = nil
        end
        for k, amount in grants do
            change(data, tonumber(k), amount)
        end
        advanceQuest(data, c, "dive_collect")
        return success({ materials = grants, gears = gears })
    elseif cmd == "purchase_item" then
        if type(p.itemname) ~= "string" or #p.itemname > 100 then
            return fail("Invalid item")
        end
        local item = c.store[p.itemname]
        if
            not item
            or (item.currency_id == 11 and item.group_name ~= "gold")
            or not integer(item.price, 0, MAX_BALANCE)
        then
            return fail("Item unavailable")
        end -- no platform-money grants
        if balance(data, item.currency_id) < item.price then
            return fail("Insufficient materials")
        end
        local bought
        local grants = {}
        if item.group_name == "blueprints" then
            for _, row in pairs(c.blueprints) do
                if row.name == item.item_name then
                    bought = row
                    break
                end
            end
            if
                not bought
                or bought.depricated ~= 0
                or bought.purchasable_at_zone > data.world.zone
                or table.find(data.blueprints, bought.blueprint_id)
            then
                return fail("Blueprint unavailable")
            end
            table.insert(data.blueprints, bought.blueprint_id)
        elseif item.grant_kind == "material" then
            if not change(data, item.grant_material, item.amount) then
                return fail("Inventory full")
            end
        elseif item.grant_kind == "salvage" then
            -- Recovered retail material popup expects a vector of IDs/amounts.
            -- The original server odds are unavailable; choose a bounded
            -- server-side random assortment with the same overall grant budget.
            local total = item.grant_amount * item.amount * 2
            local pool = { 1, 2, 3, 5, 6, 7, 8, 10 }
            for n = 1, total do
                local key = tostring(pool[math.random(1, #pool)])
                grants[key] = (grants[key] or 0) + 1
            end
            for key, amount in grants do
                if balance(data, tonumber(key)) > MAX_BALANCE - amount then
                    return fail("Inventory full")
                end
            end
            for key, amount in grants do
                change(data, tonumber(key), amount)
            end
            advanceQuest(data, c, "purchase_pack")
        elseif item.grant_kind == "moves" then
            regen(data.world, now)
            if data.world.actions + item.amount > 100 then
                return fail("Map moves full")
            end
            data.world.actions += item.amount
        else
            return fail("Item unavailable")
        end
        if not change(data, item.currency_id, -item.price) then
            return fail("Insufficient materials")
        end
        if bought then
            advanceQuest(data, c, "purchase_blueprint")
        end
        return success({ materials = grants })
    elseif cmd == "zone_goto" then
        if not integer(p.zoneid, 1, MAX_BALANCE) or not travel(data, c, p.zoneid) then
            return fail("Unknown zone")
        end
        advanceQuest(data, c, "zone_goto")
        return success()
    elseif cmd == "gs_map_move" then
        local x, y = p.map_x, p.map_y
        if not integer(x, -95, 95) or not integer(y, -95, 95) then
            return fail("Invalid destination")
        end
        local w = data.world
        local m = c.maps[tostring(w.zone)]
        regen(w, now)
        if not m or table.find(m.land, tile(m, x, y)) or w.actions <= 0 then
            return fail("Cannot sail there")
        end
        if x ~= w.x or y ~= w.y then
            if w.actions == 100 then
                w.regen_at = now
            end
            w.actions -= 1
            w.x = x
            w.y = y
            w.safe = table.find(m.safe, tile(m, x, y)) ~= nil
            advanceQuest(data, c, "gs_map_move")
        end
        return success()
    elseif cmd == "gs_quest_claim" then
        if not integer(p.quest_id, 1, MAX_BALANCE) or data.quest_index < 10 then
            return fail("Quest unavailable")
        end
        data.quest_completed = data.quest_completed or {}
        for _, q in c.quests do
            if
                q.id == p.quest_id
                and q.quest_type_id
                and q.quest_type_id ~= 1
                and q.visible ~= false
            then
                local key = tostring(q.id)
                if data.quest_completed[key] then
                    return fail("Already claimed")
                end
                if ((data.quest_progress or {})[key] or 0) < (q.target or 1) then
                    return fail("Quest not complete")
                end
                for id, amount in q.rewards or {} do
                    if balance(data, tonumber(id)) > MAX_BALANCE - amount then
                        return fail("Inventory full")
                    end
                end
                rewardQuest(data, q)
                data.quest_completed[key] = true
                return success({ materials = q.rewards or {} })
            end
        end
        return fail("Unknown quest")
    elseif cmd == "gs_quest_read" then
        if not integer(p.quest_id, 1, MAX_BALANCE) then
            return fail("Invalid quest")
        end
        local q = c.quests[data.quest_index + 1]
        if not q or q.id ~= p.quest_id then
            for _, entry in c.quests do
                if
                    entry.id == p.quest_id
                    and entry.quest_type_id ~= 1
                    and data.quest_index >= 10
                then
                    return success()
                end
            end
            return fail("Unknown quest")
        end
        advanceQuest(data, c, "read", p.quest_id)
        return success()
    elseif cmd == "ping_sonar" then
        if not change(data, 12, -1) then
            return fail("No sonar available")
        end
        advanceQuest(data, c, "ping_sonar")
        return success()
    elseif cmd == "set_fleet_battle" then
        if type(p.enabled) ~= "boolean" then
            return fail("Invalid battle mode")
        end
        data.world.fleet_battle = p.enabled
        return success()
    elseif cmd == "set_auto_safe_enabled" then
        if type(p.is_enabled) ~= "boolean" then
            return fail("Invalid option")
        end
        data.auto_safe = p.is_enabled and 1 or 0
        return success()
    elseif cmd == "discovery_goto" then
        local row = integer(p.discoveryid, 1, MAX_BALANCE) and c.discoveries[p.discoveryid]
        if not row or row.zoneLocation ~= data.world.zone then
            return fail("Unknown discovery")
        end
        if not table.find(data.discoveries, p.discoveryid) then
            table.insert(data.discoveries, p.discoveryid)
            advanceQuest(data, c, "discover")
        end
        return success()
    elseif cmd == "daring_advance" then
        Rules.updateDaring(data, c, now)
        if data.daring_paused then
            return fail(
                data.daring_lock_reason == "zone" and "Fleet BP or level exceeds this sea's limit"
                    or data.daring_lock_reason == "damage" and "Repair your fleet first"
                    or "Leave Safe Waters first"
            )
        end
        if data.world.safe then
            return fail("Daring is unavailable in safe water")
        end
        if data.daring_finish > now or data.daring_level >= 100 then
            return fail("Daring unavailable")
        end
        data.daring_level += 1
        data.daring_finish = now + 60
        data.daring_remaining = 60
        data.daring_paused = false
        -- Original localization confirms a reward, but the server-side table
        -- was lost. Use a modest reconstructed level-scaled gold reward.
        local gold = math.min(
            math.floor((25 + 5 * data.daring_level) * (data.perks and data.perks.vip and 1.25 or 1)),
            MAX_BALANCE - balance(data, 4)
        )
        change(data, 4, gold)
        advanceQuest(data, c, "daring_level")
        return success({ gold = gold, level = data.daring_level })
    end
    return fail("Unsupported command")
end
return Rules
