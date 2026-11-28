-- Experience-wide public pirate presence. Never publish wallets, admin flags,
-- credentials, or profile keys. Remote failures degrade to local ships and NPCs.
local MemoryStoreService = game:GetService("MemoryStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Static = require(ReplicatedStorage.StaticData)
local World = {}
local TTL = 50
local localRows = {}
local cache = {}
local pending = {}
local lastZone = {}
local warned = false

local function report(err)
    if not warned then
        warned = true
        warn("Pirate world directory unavailable:", err)
    end
end

local function store(zone)
    return MemoryStoreService:GetSortedMap("RaftPiratesWorldV2_" .. tostring(zone))
end

local function bp(profile)
    local points = 0
    for _, raft in profile.rafts do
        if raft.state == 0 then
            points += raft.current_bp
            for _, part in raft.components or {} do
                if part.state == 0 then
                    points += part.current_bp
                end
            end
        end
    end
    return points
end

local function copyFleet(profile)
    local rafts = {}
    for _, raft in profile.rafts do
        local row = {
            user_raft_id = raft.user_raft_id,
            raft_id = raft.raft_id,
            pos_x = raft.pos_x,
            pos_y = raft.pos_y,
            current_bp = raft.current_bp,
            state = raft.state,
            components = {},
        }
        for _, part in raft.components or {} do
            table.insert(
                row.components,
                {
                    user_raft_component_id = part.user_raft_component_id,
                    component_id = part.component_id,
                    pos_x = part.pos_x,
                    pos_y = part.pos_y,
                    current_bp = part.current_bp,
                    state = part.state,
                    flipped = part.flipped or 0,
                }
            )
        end
        table.insert(rafts, row)
    end
    return rafts
end

local function public(row)
    return {
        user_id = row.user_id,
        display_name = row.display_name,
        zone = row.zone,
        map_x = row.map_x,
        map_y = row.map_y,
        safe = row.safe,
        battle_points = row.battle_points,
        bot = row.bot == true,
        local_server = row.job_id == game.JobId,
        available = row.available,
    }
end

function World.publish(player, profile, locked)
    local id = player.UserId
    local row = {
        user_id = id,
        display_name = profile.display_name,
        zone = profile.world.zone,
        map_x = profile.world.x,
        map_y = profile.world.y,
        safe = profile.world.safe and 1 or 0,
        battle_points = bp(profile),
        job_id = game.JobId,
        updated = os.time(),
        available = not locked,
        rafts = copyFleet(profile),
    }
    localRows[id] = row
    -- Do not publish a truncated fleet. Oversized fleets remain visible but
    -- unavailable for remote snapshot challenges.
    local encoded = HttpService:JSONEncode(row)
    if #encoded > 30000 then
        row.rafts = nil
        row.available = false
    end
    if RunService:IsStudio() or id <= 0 then
        return
    end
    if pending[id] then
        return
    end
    pending[id] = true
    task.spawn(function()
        -- Serialize writes per player; coalesce changes during a yielding call.
        local sent
        repeat
            sent = localRows[id]
            if not sent then
                break
            end
            local previous = lastZone[id]
            local ok, err = pcall(function()
                store(sent.zone):SetAsync(tostring(id), sent, TTL, sent.updated)
                if previous and previous ~= sent.zone then
                    store(previous):RemoveAsync(tostring(id))
                end
            end)
            if ok then
                lastZone[id] = sent.zone
            else
                report(err)
            end
        until localRows[id] == sent
        pending[id] = nil
    end)
end

function World.remove(player)
    local id = player.UserId
    local row = localRows[id]
    localRows[id] = nil
    local zone = lastZone[id] or (row and row.zone)
    lastZone[id] = nil
    -- A TTL also cleans up crashed servers. Avoid racing a newer session.
    if zone and not RunService:IsStudio() then
        task.spawn(function()
            local ok, err = pcall(function()
                local m = store(zone)
                local current = m:GetAsync(tostring(id))
                if current and current.job_id == game.JobId then
                    m:RemoveAsync(tostring(id))
                end
            end)
            if not ok then
                report(err)
            end
        end)
    end
end

local function tile(map, x, y)
    return math.clamp(math.floor((y + 100) * map.height / 200), 0, map.height - 1) * map.width
        + math.clamp(math.floor((x + 100) * map.width / 200), 0, map.width - 1)
end
local names = { "Barnacle Bea", "Rusty Roger", "Captain Clank", "Ironbeard" }
local bots = {}

local function zoneBots(zone)
    if bots[zone] then
        return bots[zone]
    end
    local map = Static.map_collision[tostring(zone)]
    local result = {}
    bots[zone] = result
    if not map then
        return result
    end
    local candidates = {}
    for y = 0, map.height - 1 do
        for x = 0, map.width - 1 do
            local idx = y * map.width + x
            local px = math.round((x + 0.5) * 200 / map.width - 100)
            local py = math.round((y + 0.5) * 200 / map.height - 100)
            if
                math.abs(px) <= 95
                and math.abs(py) <= 95
                and not table.find(map.land, idx)
                and not table.find(map.safe, idx)
            then
                table.insert(candidates, { px, py })
            end
        end
    end
    if #candidates == 0 then
        return result
    end
    local rng = Random.new(9183 + zone)
    for i, name in names do
        if #candidates == 0 then
            break
        end
        local pos = table.remove(candidates, rng:NextInteger(1, #candidates))
        local health = 200 + zone * 100 + i * 50
        local parts = {
            {
                user_raft_component_id = 10 + i,
                component_id = 6,
                pos_x = 2,
                pos_y = 2,
                current_bp = 100,
                state = 0,
                flipped = i % 2,
            },
        }
        if zone >= 2 then
            table.insert(
                parts,
                {
                    user_raft_component_id = 20 + i,
                    component_id = 8,
                    pos_x = 4,
                    pos_y = 4,
                    current_bp = 175,
                    state = 0,
                    flipped = 0,
                }
            )
        end
        local row = {
            user_id = -10000 - zone * 10 - i,
            display_name = name .. " [Bot]",
            zone = zone,
            map_x = pos[1],
            map_y = pos[2],
            safe = 0,
            bot = true,
            available = true,
            rafts = {
                {
                    user_raft_id = 1,
                    raft_id = 5,
                    pos_x = 0,
                    pos_y = 0,
                    current_bp = health,
                    state = 0,
                    components = parts,
                },
            },
        }
        row.battle_points = bp(row)
        table.insert(result, row)
    end
    return result
end

local function remoteRows(zone)
    if RunService:IsStudio() then
        return {}
    end
    local current = cache[zone]
    if current and os.clock() - current.at < 10 then
        return current.rows
    end
    local ok, items = pcall(function()
        return store(zone):GetRangeAsync(Enum.SortDirection.Descending, 100)
    end)
    if not ok then
        report(items)
        return current and current.rows or {}
    end
    local rows = {}
    for _, item in items do
        local row = item.value
        if
            type(row) == "table"
            and row.zone == zone
            and type(row.user_id) == "number"
            and os.time() - (row.updated or 0) < TTL
        then
            rows[row.user_id] = row
        end
    end
    cache[zone] = { at = os.clock(), rows = rows }
    return rows
end

function World.list(player, zone)
    local rows = {}
    for id, row in remoteRows(zone) do
        if
            id ~= player.UserId
            and row.job_id ~= game.JobId
            and not localRows[id]
            and os.time() - (row.updated or 0) < TTL
        then
            rows[id] = row
        end
    end
    for id, row in localRows do
        if id ~= player.UserId and row.zone == zone then
            rows[id] = row
        end
    end
    for _, bot in zoneBots(zone) do
        rows[bot.user_id] = bot
    end
    local result = {}
    for _, row in rows do
        table.insert(result, public(row))
    end
    table.sort(result, function(a, b)
        return a.user_id < b.user_id
    end)
    return result
end

function World.lookup(player, zone, id)
    if id == player.UserId then
        return nil
    end
    local row = localRows[id]
    if row then
        return row.zone == zone and row or nil
    end
    if id < -10000 then
        for _, bot in zoneBots(zone) do
            if bot.user_id == id then
                return bot
            end
        end
        return nil
    end
    if RunService:IsStudio() then
        return nil
    end
    local ok, remote = pcall(function()
        return store(zone):GetAsync(tostring(id))
    end)
    if not ok then
        report(remote)
        return nil
    end
    if
        remote
        and remote.job_id ~= game.JobId
        and remote.zone == zone
        and os.time() - (remote.updated or 0) < TTL
    then
        return remote
    end
end

function World.sameTile(zone, x, y, otherX, otherY)
    local map = Static.map_collision[tostring(zone)]
    return map ~= nil and tile(map, x, y) == tile(map, otherX, otherY)
end

function World.encounter(player, profile, infos)
    if profile.world.safe then
        return nil
    end
    for _, row in infos do
        if
            row.safe == 0
            and row.available
            and row.battle_points > 0
            and World.sameTile(
                profile.world.zone,
                profile.world.x,
                profile.world.y,
                row.map_x,
                row.map_y
            )
        then
            return row
        end
    end
end
return World
