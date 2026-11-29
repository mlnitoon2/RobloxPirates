-- Durable, monotonic damage inbox. ProfileStore is only mutated by the
-- server that owns the active player session.
local Raid = {}
local WEEK = 604800
Raid.WEEK = WEEK

function Raid.eligible(row, now)
    return row
        and row.offline_at
        and now >= row.offline_at
        and now - row.offline_at < WEEK
        and row.safe == 0
        and row.available
        and row.rafts
        and row.battle_points > 0
end

function Raid.rank(job, zone, id)
    local hash = 5381
    local key = job .. ":" .. tostring(zone) .. ":" .. tostring(id)
    for i = 1, #key do
        hash = (hash * 33 + string.byte(key, i)) % 2147483647
    end
    -- Mix nearby user IDs so adjacent IDs don't always cluster.
    hash = bit32.bxor(hash, bit32.rshift(hash, 16))
    hash = (hash * 65599) % 4294967296
    hash = bit32.bxor(hash, bit32.rshift(hash, 13))
    hash = (hash * 65599) % 4294967296
    return bit32.bxor(hash, bit32.rshift(hash, 16))
end

function Raid.sample(rows, job, zone, whole, now, limit)
    local ranked = {}
    for _, row in rows do
        if Raid.eligible(row, now) and (row.fleet_battle == true) == whole then
            table.insert(ranked, { row = row, rank = Raid.rank(job, zone, row.owner_id) })
        end
    end
    table.sort(ranked, function(a, b)
        if a.rank == b.rank then
            return a.row.owner_id < b.row.owner_id
        end
        return a.rank < b.rank
    end)
    local selected = {}
    for i = 1, math.min(#ranked, limit) do
        local row = ranked[i].row
        selected[row.user_id] = row
    end
    return selected
end

local function key(raft, part)
    return tostring(raft) .. ":" .. tostring(part or 0)
end

function Raid.recordDamage(record, changes)
    record.pending = record.pending or {}
    local nextSeq = (record.seq or 0) + 1
    local changed = false
    local function hit(raft, part, bp)
        local target = part or raft
        if target.state ~= 0 or bp >= target.current_bp then
            return
        end
        target.current_bp = math.max(0, bp)
        if target.current_bp == 0 then
            target.state = 2
        end
        local partId = part and part.user_raft_component_id
        record.pending[key(raft.user_raft_id, partId)] = {
            seq = nextSeq,
            raft = raft.user_raft_id,
            raftType = raft.raft_id,
            part = partId or 0,
            partType = part and part.component_id or 0,
            bp = target.current_bp,
        }
        changed = true
    end
    for _, change in changes do
        for _, raft in record.row.rafts do
            if raft.user_raft_id ~= change.id then
                continue
            end
            hit(raft, nil, change.bp)
            for _, p in change.components do
                for _, part in raft.components do
                    if part.user_raft_component_id == p.id then
                        hit(raft, part, p.bp)
                        break
                    end
                end
            end
            break
        end
    end
    if changed then
        record.seq = nextSeq
    end
    local bp = 0
    for _, raft in record.row.rafts do
        if raft.state == 0 then
            bp += raft.current_bp
            for _, p in raft.components do
                if p.state == 0 then
                    bp += p.current_bp
                end
            end
        end
    end
    record.row.battle_points = bp
    record.row.raid_revision = record.seq or 0
    local armed = false
    for _, raft in record.row.rafts do
        if raft.state == 0 and raft.current_bp > 0 and raft.raft_id ~= 1 and raft.raft_id ~= 41 then
            for _, part in raft.components do
                local id = part.component_id
                if
                    part.state == 0
                    and part.current_bp > 0
                    and (id == 2 or id == 4 or (id >= 6 and id <= 38 and id ~= 13 and id ~= 14))
                then
                    armed = true
                    break
                end
            end
        end
        if armed then
            break
        end
    end
    record.row.available = armed
end

function Raid.apply(profile, record)
    local previous = profile.offline_damage_seq or 0
    if (record.seq or 0) <= previous then
        return false
    end
    for _, hit in record.pending or {} do
        if hit.seq <= previous then
            continue
        end
        for _, raft in profile.rafts do
            if raft.user_raft_id ~= hit.raft or raft.raft_id ~= hit.raftType then
                continue
            end
            local target
            if hit.part == 0 then
                target = raft
            else
                for _, p in raft.components do
                    if p.user_raft_component_id == hit.part and p.component_id == hit.partType then
                        target = p
                        break
                    end
                end
            end
            if target and target.state == 0 then
                target.current_bp = math.min(target.current_bp, hit.bp)
                if target.current_bp == 0 then
                    target.state = 2
                end
            end
            break
        end
    end
    profile.offline_damage_seq = record.seq
    return true
end
return Raid
