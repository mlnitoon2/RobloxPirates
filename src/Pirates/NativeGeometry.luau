local NativeGeometry = {}

-- Fighter animation sound is only enabled for an explicitly initiated battle attack.

function NativeGeometry.fighter(id)
    return id == 2 or id == 4 or (id >= 6 and id <= 38 and id ~= 13 and id ~= 14)
end

function NativeGeometry.idleComposition(group)
    if not group then
        return nil
    end
    local idle = group.idle or group.Idle or group.idle_front or group["idle front"]
    if idle then
        return idle
    end
    local names = {}
    for name in group do
        if string.lower(name):match("^%s*idle") then
            table.insert(names, name)
        end
    end
    table.sort(names)
    return group[names[1]]
end

-- Native artwork origin: 384x192 logical raft diamond, with optional
-- transparent padding in the backing texture. Offset is independent of PNG size.

function NativeGeometry.raftOrigin(centerX, centerY, scale)
    return centerX - 192 * scale, centerY - 96 * scale
end

-- GridSprite::UpdateParticles compares health against constants 0.5 and
-- 0.75 in libraftpirates.so (ARM symbol at 0x5cdff0, constants at 0xa64ec0).

function NativeGeometry.particleAllowed(name, health, state)
    local threshold
    if name == "particles/raft_item_fire.psi" or name == "raft_item_fire.psi" then
        threshold = 0.5
    elseif name == "particles/raft_item_smoke.psi" or name == "raft_item_smoke.psi" then
        threshold = 0.75
    else
        return true
    end
    return state == 0 and health <= threshold
end

-- Trace the exact union of occupied cells, including interior holes.
-- Coordinates are in cell-center space. Merge collinear neighboring edges
-- so every long side is drawn once, rather than as a chain of short strokes.

function NativeGeometry.footprintSegments(cells)
    local occupied, horizontal, vertical = {}, {}, {}
    local function key(x, y)
        return x .. ":" .. y
    end
    local function edge(groups, line, start)
        groups[line] = groups[line] or {}
        groups[line][start] = true
    end
    for _, cell in cells do
        occupied[key(cell.X, cell.Y)] = true
    end
    for _, cell in cells do
        local x, y = cell.X, cell.Y
        if not occupied[key(x, y - 1)] then
            edge(horizontal, y - 0.5, x - 0.5)
        end
        if not occupied[key(x, y + 1)] then
            edge(horizontal, y + 0.5, x - 0.5)
        end
        if not occupied[key(x - 1, y)] then
            edge(vertical, x - 0.5, y - 0.5)
        end
        if not occupied[key(x + 1, y)] then
            edge(vertical, x + 0.5, y - 0.5)
        end
    end
    local segments = {}
    local function merge(groups, isHorizontal)
        local lines = {}
        for coordinate in groups do
            table.insert(lines, coordinate)
        end
        table.sort(lines)
        for _, coordinate in lines do
            local starts = groups[coordinate]
            local ordered = {}
            for start in starts do
                table.insert(ordered, start)
            end
            table.sort(ordered)
            for _, start in ordered do
                if not starts[start - 1] then
                    local finish = start + 1
                    while starts[finish] do
                        finish += 1
                    end
                    local segment = isHorizontal and { start, coordinate, finish, coordinate }
                        or { coordinate, start, coordinate, finish }
                    table.insert(segments, segment)
                end
            end
        end
    end
    merge(horizontal, true)
    merge(vertical, false)
    return segments
end

-- Two positions per merged perimeter edge, with a cap for complex footprints.
-- The retail routine samples geometry; evenly spaced positions avoid overlaps.

function NativeGeometry.balloonAnchors(cells, limit)
    local points = {}
    for _, edge in NativeGeometry.footprintSegments(cells) do
        for _, t in { 0.25, 0.75 } do
            table.insert(
                points,
                { edge[1] + (edge[3] - edge[1]) * t, edge[2] + (edge[4] - edge[2]) * t }
            )
        end
    end
    if #points == 0 then
        return { { -0.25, 0 }, { 0.25, 0 } }
    end
    if #points <= (limit or 24) then
        return points
    end
    local sampled = {}
    for i = 1, limit do
        table.insert(sampled, points[math.floor((i - 1) * #points / limit) + 1])
    end
    return sampled
end

function NativeGeometry.footprintCenter(cells)
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for _, p in cells do
        minX, minY = math.min(minX, p.X), math.min(minY, p.Y)
        maxX, maxY = math.max(maxX, p.X), math.max(maxY, p.Y)
    end
    if minX == math.huge then
        return 0, 0
    end
    return (minX + maxX) / 2, (minY + maxY) / 2
end

-- The original animation pack contains both _front/_back pairs and
-- unsuffixed front compositions with a separate _back file.

function NativeGeometry.backAnimationPath(asset)
    if not asset or asset:match("_back%.bin$") then
        return nil
    end
    return (asset:gsub("_front%.bin$", ".bin"):gsub("%.bin$", "_back.bin"))
end

-- AccessorySprite::GetTimeString delegates to the native time formatter.

function NativeGeometry.timeString(seconds)
    local n = math.max(0, math.floor(seconds))
    if n == 0 then
        return "Ready"
    end
    local parts = {}
    for _, unit in { { 86400, "day" }, { 3600, "hour" }, { 60, "minute" }, { 1, "second" } } do
        local count = math.floor(n / unit[1])
        n %= unit[1]
        if count > 0 then
            table.insert(parts, tostring(count) .. " " .. unit[2] .. (count == 1 and "" or "s"))
        end
    end
    if #parts == 1 then
        return parts[1]
    end
    return table.concat(parts, ", ", 1, #parts - 1) .. " and " .. parts[#parts]
end

return NativeGeometry
