local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerState = require(ReplicatedStorage.Libraries.PlayerState.PlayerStateServer)

local Rules = require(script.Parent.OfflineRaidRules)
local Raid = {}
local store = DataStoreService:GetDataStore("RaftPiratesOfflineRaidsV2")
local sessions = {}
local studio = {}
local LEASE = 330
local profileStore, keyPrefix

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

-- Reserve the login before PlayerState.Init. Do not load a profile while
-- another server is in the middle of committing its offline damage.

function Raid.beginLogin(player)
    local token = game.JobId .. ":" .. HttpService:GenerateGUID(false)
    local deadline = os.clock() + 25
    repeat
        local now = os.time()
        local ok, record = update(player.UserId, function(old)
            local row = old or { seq = 0, pending = {} }
            if row.writing and row.writing.expires > now then
                return nil
            end
            row.writing = nil
            row.session = token
            row.online = true
            row.lease = nil
            return row
        end)
        if ok and record and record.session == token then
            sessions[player] = token
            return true
        end
        if not player.Parent then
            return false
        end
        task.wait(1)
    until os.clock() >= deadline
    return false
end

function Raid.open(player, profile)
    local id = player.UserId
    local token = sessions[player]
    if not token then
        return false
    end
    -- Obtain the actual configured store/key from PlayerState, rather than
    -- guessing the DataStore name or bypassing the profile session lock.
    local active = PlayerState.GetProfile(player)
    if active and type(active.Key) == "string" and active.ProfileStore then
        local suffix = "_" .. tostring(id)
        if active.Key:sub(-#suffix) == suffix then
            keyPrefix = active.Key:sub(1, #active.Key - #suffix)
            profileStore = active.is_mock and active.ProfileStore.Mock or active.ProfileStore
        end
    end
    local ack = profile.offline_damage_seq or 0
    local ok, record = update(id, function(old)
        if not old or old.session ~= token or not old.online then
            return nil
        end
        local row = old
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
        old.writing = nil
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
        if old.writing and old.writing.expires > now then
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

-- SetOfflineData can queue unconditional writes to another active server.
-- Instead use PlayerState.GetProfile's real ProfileStore to take an exclusive
-- offline session and modify only the damage fields of the latest profile.

local function saveOffline(owner, record)
    if not profileStore or not keyPrefix then
        return false
    end
    local key = keyPrefix .. "_" .. tostring(owner)
    local seen, view = pcall(function()
        return profileStore:GetAsync(key)
    end)
    if not seen or not view or view.Session then
        return false
    end
    local deadline = os.clock() + 5
    local ok, profile = pcall(function()
        return profileStore:StartSessionAsync(key, {
            Cancel = function()
                return os.clock() >= deadline
            end,
        })
    end)
    if not ok or not profile then
        return false
    end
    local success, valid = pcall(function()
        local pirates = profile.Data.Pirates
        if type(pirates) ~= "table" or type(pirates.rafts) ~= "table" then
            return false
        end
        if Rules.apply(pirates, record) then
            pirates.revision = (pirates.revision or 0) + 1
        end
        return (pirates.offline_damage_seq or 0) >= (record.seq or 0)
    end)
    profile:EndSession()
    if not success or not valid then
        return false
    end
    -- Verify against the actual saved profile, not PlayerState's local
    -- player lookup (which may see a joining player before Init finishes).
    deadline = os.clock() + 18
    repeat
        task.wait(1)
        local readOK, stored = pcall(function()
            return profileStore:GetAsync(key)
        end)
        local data = readOK and stored and not stored.Session and stored.Data
        if
            type(data) == "table"
            and type(data.Pirates) == "table"
            and (data.Pirates.offline_damage_seq or 0) >= (record.seq or 0)
        then
            return true
        end
    until os.clock() >= deadline
    return false
end

function Raid.commit(owner, match, round, changes)
    local now = os.time()
    local writer = HttpService:GenerateGUID(false)
    local ok, record = update(owner, function(old)
        if not old or old.online then
            return nil
        end
        if old.writing and old.writing.expires > now then
            return nil
        end
        local already = old.lastMatch == match and (old.lastRound or 0) >= round
        if not already then
            if
                not old.lease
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
        end
        old.writing = { token = writer, expires = now + 90 }
        return old
    end)
    if not ok then
        return false, "retry"
    end
    if not record or not record.writing or record.writing.token ~= writer then
        return false, "closed"
    end
    local saved = saveOffline(owner, record)
    local finished, final = update(owner, function(old)
        if not old or not old.writing or old.writing.token ~= writer then
            return nil
        end
        old.writing = nil
        return old
    end)
    if not saved or not finished or not final then
        return false, "retry"
    end
    return true, final.row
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
