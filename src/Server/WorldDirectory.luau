-- Experience-wide public pirate presence. Never publish wallets, admin flags,
-- credentials, or profile keys. Remote failures degrade to local ships and NPCs.
local MemoryStoreService = game:GetService("MemoryStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Static = require(ReplicatedStorage.StaticData)
local Bosses = require(ReplicatedStorage.StaticData.Bosses)
local BossFleet = require(script.Parent.BossFleet)
local Crew = require(script.Parent.CrewGenerator)
local Rules = require(script.Parent.Rules)
local catalogue = Rules.catalogue(Static)
local OfflineRaid = require(script.Parent.OfflineRaidService)
local OfflineRules = require(script.Parent.OfflineRaidRules)
local World = {}
local TTL = 50
local localRows = {}
local cache = {}
local pending = {}
local lastZone = {}
local ghostCache, ghostLocal = {}, {}
local JOB_SEED = game.JobId ~= "" and game.JobId or HttpService:GenerateGUID(false)
local MAX_OFFLINE_PER_ZONE = 8
local lastLiveWrite = {}
local MAX_LOCAL_GHOSTS = 100
local GHOST_TTL = 7 * 24 * 60 * 60
local GHOST_BASE = 1000000000000

local function ghostStore(zone)
    return MemoryStoreService:GetSortedMap("PirateOfflineV2_" .. zone)
end

local function ghostID(id)
    return -GHOST_BASE - id
end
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
            table.insert(row.components, {
                user_raft_component_id = part.user_raft_component_id,
                component_id = part.component_id,
                pos_x = part.pos_x,
                pos_y = part.pos_y,
                current_bp = part.current_bp,
                state = part.state,
                flipped = part.flipped or 0,
            })
        end
        table.insert(rafts, row)
    end
    return rafts
end

local function public(row)
    return {
        user_id = row.user_id,
        display_name = row.display_name,
        vip = row.vip == true,
        zone = row.zone,
        map_x = row.map_x,
        map_y = row.map_y,
        safe = row.safe,
        fleet_battle = row.fleet_battle == true,
        battle_points = row.battle_points,
        bot = row.bot == true,
        snapshot = row.snapshot == true,
        boss = row.boss == true,
        local_server = row.job_id == game.JobId,
        available = row.available,
    }
end

function World.publishOffline(row)
    if not row or not row.offline_at then
        return
    end
    local id = row.user_id
    ghostLocal[id] = row
    local slot = ghostCache[row.zone]
    if slot then
        slot.rows[id] = row
    end
    local count, oldest, oldestTime = 0, nil, math.huge
    for key, item in ghostLocal do
        count += 1
        if key ~= id and item.offline_at < oldestTime then
            oldest, oldestTime = key, item.offline_at
        end
    end
    if count > MAX_LOCAL_GHOSTS and oldest then
        ghostLocal[oldest] = nil
    end
    if RunService:IsStudio() then
        return
    end
    local remaining = GHOST_TTL - (os.time() - row.offline_at)
    if remaining <= 0 then
        return
    end
    local ok, err = pcall(function()
        ghostStore(row.zone):UpdateAsync(tostring(id), function(old)
            if
                old
                and (
                    old.offline_at > row.offline_at
                    or (
                        old.generation == row.generation
                        and (old.raid_revision or 0) > (row.raid_revision or 0)
                    )
                )
            then
                return nil
            end
            return row, row.offline_at
        end, remaining)
    end)
    if not ok then
        report(err)
    end
end

function World.removeOffline(row)
    ghostLocal[row.user_id] = nil
    local slot = ghostCache[row.zone]
    if slot then
        slot.rows[row.user_id] = nil
    end
    if RunService:IsStudio() then
        return
    end
    local ok, err = pcall(function()
        ghostStore(row.zone):RemoveAsync(tostring(row.user_id))
    end)
    if not ok then
        report(err)
    end
end

local function ghosts(zone)
    local rows = {}
    for id, row in ghostLocal do
        if not OfflineRules.eligible(row, os.time()) then
            ghostLocal[id] = nil
        elseif row.zone == zone then
            rows[id] = row
        end
    end
    if RunService:IsStudio() then
        return rows
    end
    local current = ghostCache[zone]
    if not current or os.clock() - current.at >= 45 then
        local slot = { at = os.clock(), rows = current and current.rows or {} }
        ghostCache[zone] = slot
        local ok, items = pcall(function()
            return ghostStore(zone):GetRangeAsync(Enum.SortDirection.Descending, 100)
        end)
        if ok then
            local data = {}
            for _, item in items do
                local row = item.value
                if
                    type(row) == "table"
                    and OfflineRules.eligible(row, os.time())
                    and row.snapshot == true
                    and row.zone == zone
                    and row.rafts
                    and type(row.owner_id) == "number"
                    and row.user_id == ghostID(row.owner_id)
                then
                    data[row.user_id] = row
                end
            end
            slot.rows = data
        else
            report(items)
        end
        current = slot
    end
    -- The shared index is authoritative for discovery in published servers;
    -- local copies are only a fallback if the index read failed.
    local result = {}
    for id, row in current.rows do
        if OfflineRules.eligible(row, os.time()) then
            result[id] = row
        end
    end
    return result
end

function World.publish(player, profile, locked)
    local id = player.UserId
    local row = {
        user_id = id,
        display_name = profile.display_name,
        vip = profile.perks and profile.perks.vip == true or false,
        zone = profile.world.zone,
        map_x = profile.world.x,
        map_y = profile.world.y,
        safe = profile.world.safe and 1 or 0,
        fleet_battle = profile.world.fleet_battle == true,
        battle_points = bp(profile),
        job_id = game.JobId,
        updated = os.time(),
        available = not locked,
        rafts = copyFleet(profile),
    }
    local previousRow = localRows[id]
    localRows[id] = row
    -- Do not publish a truncated fleet. Oversized fleets remain visible but
    -- unavailable for remote snapshot challenges.
    local encodedOK, encoded = pcall(HttpService.JSONEncode, HttpService, row)
    if not encodedOK or #encoded > 30000 then
        row.rafts = nil
        row.available = false
    end
    if RunService:IsStudio() or id <= 0 then
        return
    end
    if pending[id] then
        return
    end
    local previous = lastLiveWrite[id]
    local moved = not previousRow
        or previousRow.zone ~= row.zone
        or previousRow.map_x ~= row.map_x
        or previousRow.map_y ~= row.map_y
        or previousRow.available ~= row.available
        or previousRow.fleet_battle ~= row.fleet_battle
        or previousRow.safe ~= row.safe
    if previous and not moved and os.clock() - previous < 15 then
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
                lastLiveWrite[id] = os.clock()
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
    local offline
    if row and row.safe == 0 and row.rafts and row.battle_points > 0 then
        offline = table.clone(row)
        offline.user_id = ghostID(id)
        offline.owner_id = id
        offline.snapshot = true
        offline.job_id = nil
        offline.available = true
    end
    local saved = OfflineRaid.close(player, offline)
    if saved then
        World.publishOffline(saved)
    end
    lastLiveWrite[id] = nil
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
local names = {
    "Barnacle Bea",
    "Rusty Roger",
    "Captain Clank",
    "Ironbeard",
    "The Copper Gull",
    "Rivet Rose",
    "Misty Mara",
    "Blackwater Jack",
    "Salty Circuit",
    "Copper Crow",
    "Cobalt Corsair",
    "Davy Sparks",
    "Pegleg Piper",
    "Greasebeard",
    "The Rust Bucket",
    "Stormy Stella",
    "Cutlass Clyde",
    "Wrench Wally",
    "Rogue Riveter",
    "Captain Cog",
    "Tinfin",
    "The Old Compass",
    "Brass Banshee",
    "Cranky Crab",
    "Sable Skipper",
    "Gadget Gertie",
    "The Broken Oar",
    "Rumble Reef",
    "Quiet Kraken",
    "Piston Pete",
    "Waverider",
    "Gilded Gull",
    "The Scupper",
    "Deckhand Dot",
    "Riptide Rex",
    "Hollow Hull",
    "The Sea Shanty",
    "Mackerel Max",
    "Bolt Betty",
    "Sprocket Sam",
    "The Jade Anchor",
    "Redfin Raven",
    "The Wandering Wheel",
    "Soggy Socks",
    "Steam Sails",
    "Coral Cutter",
    "Captain Tinker",
    "Harbor Ghost",
    "The Iron Pearl",
    "Lost Lantern",
    "The Wobbly Mast",
    "Nautilus Nell",
    "Tidal Tom",
    "Admiral Axle",
    "The Brass Boot",
    "Oil Slick Ollie",
    "Cannonball Cass",
    "The Salt Shaker",
    "Creaky Keel",
    "Dreadful Dirk",
    "Lobster Lucy",
    "The Brass Baron",
    "The Blue Bucket",
    "Hookline Hugo",
    "Mainsail Maggie",
    "The Copper Compass",
    "Siren Sally",
    "Midnight Marlin",
    "Rattletrap",
    "Foamrunner",
    "Coral Crow",
    "The Bent Nail",
    "Sandy Spanner",
    "The Laughing Eel",
    "Crimson Current",
    "Buccaneer Buzz",
    "The Leaky Legend",
    "Captain Cinder",
    "Skull & Spanner",
    "Briny Briar",
    "The Phantom Fin",
    "Flintlock Finn",
    "The Gutter Gull",
    "Anchor Annie",
    "The Drifting Gear",
    "Biscuit Bill",
    "The Sea Wasp",
    "Foghorn Felix",
    "The Roaring Rivet",
    "Saltwater Sage",
    "The Rolling Barrel",
    "The Steel Squid",
    "Barnacle Bess",
    "The Dented Drum",
    "Captain Kelp",
    "The Rusty Crown",
    "Wicked Winch",
    "The Coral Crown",
    "Skipper Switch",
    "Stormhook",
    "The Rusted Rudder",
    "The Kraken's Kettle",
    "The Sinking Star",
    "Brass Buccaneer",
    "Mainspring Molly",
    "The Crooked Hook",
    "Bellowing Bolt",
    "The Empty Barrel",
    "Moonlit Marauder",
    "Turbine Tess",
    "The Clanking Crab",
    "Neptune's Nut",
    "The Ghost Gear",
    "The Red Ratchet",
    "The Shattered Sail",
    "Porthole Polly",
    "The Golden Gasket",
    "Iron Current",
    "The Scarlet Spoke",
    "The Last Lifeboat",
    "The Storm Lantern",
    "Keelhaul Kit",
    "Copperhead",
    "The Chattering Chest",
}
local random = Random.new()
for i = #names, 2, -1 do
    local j = random:NextInteger(1, i)
    names[i], names[j] = names[j], names[i]
end
local definitions = {}
for _, d in Static.grid_objects do
    local _, body = d.data_string:match("^(%d+);([^;]+)")
    local offsets = {}
    for x, y in (body or ""):gmatch("(%-?%d+),(%-?%d+)") do
        table.insert(offsets, { tonumber(x), tonumber(y) })
    end
    definitions[d.object_id] = { bp = d.battle_points, cells = offsets }
end

local function botFleet(zone, tier, rng)
    local count = tier <= 2 and 1 or tier == 3 and math.min(3, zone + 1) or math.min(5, zone + 2)
    local fleet, used = {}, {}
    local nextId = 100
    for i = 1, count do
        local x, y = 0, 0
        if i > 1 then
            local choices = {}
            for _, raft in fleet do
                for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
                    local px, py = raft.pos_x + d[1], raft.pos_y + d[2]
                    if not used[px .. ":" .. py] then
                        table.insert(choices, { px, py })
                    end
                end
            end
            local pos = choices[rng:NextInteger(1, #choices)]
            x, y = pos[1], pos[2]
        end
        used[x .. ":" .. y] = true
        local base = 5
        local hp = tier == 1 and rng:NextInteger(350, 800) or definitions[base].bp
        local raft = {
            user_raft_id = i,
            raft_id = base,
            pos_x = x,
            pos_y = y,
            current_bp = hp,
            state = 0,
            components = {},
        }
        nextId = Crew.populate(catalogue, raft, zone, tier, rng, nextId, Rules.canPlace)
        table.insert(fleet, raft)
    end
    return fleet
end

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
    local rng = Random.new(random:NextInteger(1, 2147483646))
    local perZone = 6
    for i = 1, perZone do
        if #candidates == 0 then
            break
        end
        local name = names[(zone - 1) * perZone + i]
        if not name then
            break
        end
        local pos
        if i == 1 then
            pos = table.remove(candidates, rng:NextInteger(1, #candidates))
        else
            local bestIndex, bestDistance = 1, -1
            for index, candidate in candidates do
                local nearest = math.huge
                for _, existing in result do
                    nearest = math.min(
                        nearest,
                        (candidate[1] - existing.map_x) ^ 2 + (candidate[2] - existing.map_y) ^ 2
                    )
                end
                if nearest > bestDistance then
                    bestIndex, bestDistance = index, nearest
                end
            end
            pos = table.remove(candidates, bestIndex)
        end
        local tier = i <= 2 and 1 or i <= 4 and 2 or i == 5 and 3 or 4
        local row = {
            user_id = -10000 - zone * 100 - i,
            display_name = name,
            zone = zone,
            map_x = pos[1],
            map_y = pos[2],
            safe = 0,
            bot = true,
            fleet_battle = i % 2 == 0,
            bot_tier = tier,
            available = true,
            rafts = botFleet(zone, i % 2 == 0 and math.max(3, tier) or tier, rng),
        }
        row.battle_points = bp(row)
        table.insert(result, row)
    end
    local config = Bosses[zone]
    if config and #candidates > 0 then
        local bestIndex, bestDistance = 1, -1
        for index, candidate in candidates do
            local nearest = math.huge
            for _, existing in result do
                nearest = math.min(
                    nearest,
                    (candidate[1] - existing.map_x) ^ 2 + (candidate[2] - existing.map_y) ^ 2
                )
            end
            if nearest > bestDistance then
                bestIndex, bestDistance = index, nearest
            end
        end
        local pos = candidates[bestIndex]
        for mode = 0, 1 do
            local whole = mode == 1
            local row = {
                user_id = -10000 - zone * 100 - 90 - mode,
                display_name = config.Name,
                zone = zone,
                map_x = pos[1],
                map_y = pos[2],
                safe = 0,
                bot = true,
                boss = true,
                bot_tier = 4,
                fleet_battle = whole,
                available = true,
                boss_reward = math.floor(config.Gold * (whole and 1.5 or 1)),
                rafts = BossFleet.build(catalogue, config, whole),
            }
            row.battle_points = bp(row)
            table.insert(result, row)
        end
    end
    return result
end

local function remoteRows(zone)
    if RunService:IsStudio() then
        return {}
    end
    local current = cache[zone]
    if current and os.clock() - current.at < 15 then
        return current.rows
    end
    cache[zone] = { at = os.clock(), rows = current and current.rows or {} }
    local ok, items = pcall(function()
        return store(zone):GetRangeAsync(Enum.SortDirection.Descending, 60)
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
    local own = localRows[player.UserId]
    local whole = own and own.fleet_battle == true or false
    for id, row in
        OfflineRules.sample(ghosts(zone), JOB_SEED, zone, whole, os.time(), MAX_OFFLINE_PER_ZONE)
    do
        if
            row.owner_id ~= player.UserId
            and not localRows[row.owner_id]
            and not rows[row.owner_id]
        then
            rows[id] = row
        end
    end
    for _, row in rows do
        if (row.fleet_battle == true) == whole then
            table.insert(result, public(row))
        end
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
    if id < -GHOST_BASE then
        local own = localRows[player.UserId]
        local ghost = OfflineRules.sample(
            ghosts(zone),
            JOB_SEED,
            zone,
            own and own.fleet_battle == true or false,
            os.time(),
            MAX_OFFLINE_PER_ZONE
        )[id]
        if
            ghost
            and ghost.owner_id ~= player.UserId
            and not localRows[ghost.owner_id]
            and ghost.zone == zone
        then
            return ghost
        end
        return nil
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
            and (row.fleet_battle == true) == (profile.world.fleet_battle == true)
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

function World.emptyTile(player, profile)
    local world = profile.world
    local map = Static.map_collision[tostring(world.zone)]
    if not map then
        return nil
    end
    local occupied = {}
    for _, row in World.list(player, world.zone) do
        occupied[tile(map, row.map_x, row.map_y)] = true
    end
    local current = tile(map, world.x, world.y)
    local bestX, bestY, bestDistance
    for y = 0, map.height - 1 do
        for x = 0, map.width - 1 do
            local index = y * map.width + x
            if
                index ~= current
                and not occupied[index]
                and not table.find(map.land, index)
                and not table.find(map.safe, index)
            then
                local px = math.round((x + 0.5) * 200 / map.width - 100)
                local py = math.round((y + 0.5) * 200 / map.height - 100)
                local distance = (px - world.x) ^ 2 + (py - world.y) ^ 2
                if
                    math.abs(px) <= 95
                    and math.abs(py) <= 95
                    and (not bestDistance or distance < bestDistance)
                then
                    bestX, bestY, bestDistance = px, py, distance
                end
            end
        end
    end
    return bestX, bestY
end
-- Keep idle live captains visible without cloning their full profile every tick.

function World.start()
    task.spawn(function()
        while task.wait(5) do
            if not RunService:IsStudio() then
                for id, row in localRows do
                    if not pending[id] and os.clock() - (lastLiveWrite[id] or 0) >= 25 then
                        pending[id] = true
                        task.spawn(function()
                            local sent = localRows[id]
                            if sent then
                                local copy = table.clone(sent)
                                copy.updated = os.time()
                                local ok, err = pcall(function()
                                    store(copy.zone):SetAsync(tostring(id), copy, TTL, copy.updated)
                                end)
                                if ok then
                                    lastLiveWrite[id] = os.clock()
                                    lastZone[id] = copy.zone
                                else
                                    report(err)
                                end
                                if localRows[id] == sent then
                                    localRows[id] = copy
                                end
                            end
                            pending[id] = nil
                        end)
                    end
                end
            end
        end
    end)
end
return World
