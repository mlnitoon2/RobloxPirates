local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Rules = require(script.Parent.OfflineRaidRules)
local Raid = {}
local store = DataStoreService:GetDataStore("RaftPiratesOfflineRaidsV2")
local sessions = {}
local studio = {}
local LEASE = 330

local function update(id, transform)
    if RunService:IsStudio() then
        local row = transform(studio[id])
        if row then
            studio[id] = row
        end
        return true, row
    end
    local ok, row = pcall(function()
        return store:UpdateAsync("p:" .. id, transform)
    end)
    if not ok then
        warn("Offline raid storage:", row)
        return false, nil
    end
    return true, row
end

function Raid.open(player, profile)
    local id = player.UserId
    local token = game.JobId .. ":" .. HttpService:GenerateGUID(false)
    local ack = profile.offline_damage_seq or 0
    local ok, record = update(id, function(old)
        local row = old or { seq = 0, pending = {} }
        row.session = token
        row.online = true
        row.lease = nil
        -- Only prune damage whose receipt was already present in the loaded
        -- saved profile, never merely because it was applied in memory.
        for key, hit in row.pending or {} do
            if hit.seq <= ack then
                row.pending[key] = nil
            end
        end
        return row
    end)
    if not ok or not record or record.session ~= token then
        return false
    end
    sessions[player] = token
    Rules.apply(profile, record)
    return true, record.row
end

function Raid.close(player, row)
    local token = sessions[player]
    sessions[player] = nil
    if not token then
        return nil
    end
    local now = os.time()
    local ok, record = update(player.UserId, function(old)
        if not old or old.session ~= token then
            return nil
        end
        old.online = false
        old.lease = nil
        old.row = row
        if row then
            row.offline_at = now
            row.updated = now
            row.generation = token
            row.raid_revision = old.seq or 0
        end
        return old
    end)
    if ok and record and not record.online then
        return record.row
    end
end

function Raid.acquire(owner, match, expected, zone, whole)
    local now = os.time()
    local ok, record = update(owner, function(old)
        if
            not old
            or old.online
            or not Rules.eligible(old.row, now)
            or old.row.generation ~= expected
            or old.row.zone ~= zone
            or (old.row.fleet_battle == true) ~= whole
        then
            return nil
        end
        if old.lease and old.lease.match ~= match and old.lease.expires > now then
            return nil
        end
        old.lease = { match = match, expires = now + LEASE }
        return old
    end)
    if ok and record and record.lease and record.lease.match == match then
        return record.row
    end
end

function Raid.commit(owner, match, round, changes)
    local now = os.time()
    local ok, record = update(owner, function(old)
        if not old then
            return nil
        end
        -- Retry after an ambiguous network failure without applying a round twice.
        if old.lastMatch == match and (old.lastRound or 0) >= round then
            return old
        end
        if
            old.online
            or not old.lease
            or old.lease.match ~= match
            or old.lease.expires <= now
            or not Rules.eligible(old.row, now)
        then
            return nil
        end
        Rules.recordDamage(old, changes)
        old.lastMatch = match
        old.lastRound = round
        old.lease.expires = now + LEASE
        return old
    end)
    if not ok then
        return false, "retry"
    end
    if not record or record.lastMatch ~= match or record.lastRound < round then
        return false, "closed"
    end
    return true, not record.online and record.row or nil
end

function Raid.release(owner, match)
    task.spawn(function()
        update(owner, function(old)
            if not old or not old.lease or old.lease.match ~= match then
                return nil
            end
            old.lease = nil
            return old
        end)
    end)
end
return Raid
