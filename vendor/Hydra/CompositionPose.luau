-- Hydra Rev1.5 property tracks. Key flag 0 interpolates, other flags hold.
local Pose = {}

local function sample(keys, t, defaults)
    if not keys or #keys == 0 or t ~= t or math.abs(t) == math.huge then
        return table.unpack(defaults)
    end
    local lo, hi = 1, #keys
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        if keys[mid][1] <= t then
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    local a = keys[math.max(1, hi)]
    local b = keys[lo]
    if hi < 1 or not b or a[2] ~= 0 or b[1] <= a[1] then
        return table.unpack(a, 3, #a)
    end
    local u = (t - a[1]) / (b[1] - a[1])
    local result = {}
    for i = 3, #a do
        result[i - 2] = a[i] + (b[i] - a[i]) * u
    end
    return table.unpack(result)
end

local function sprite(keys, t)
    local value = ""
    for _, k in ipairs(keys or {}) do
        if k[1] > t then
            break
        end
        value = k[3]
    end
    return value
end

local function multiply(a, b)
    return {
        a[1] * b[1] + a[3] * b[2],
        a[2] * b[1] + a[4] * b[2],
        a[1] * b[3] + a[3] * b[4],
        a[2] * b[3] + a[4] * b[4],
        a[1] * b[5] + a[3] * b[6] + a[5],
        a[2] * b[5] + a[4] * b[6] + a[6],
    }
end
local identity = { 1, 0, 0, 1, 0, 0 }
local metadata = setmetatable({}, { __mode = "k" })

local function prepare(comp)
    if metadata[comp] then
        return metadata[comp]
    end
    local order, parents, names, byOrder = {}, {}, {}, {}
    for i, l in ipairs(comp.layers) do
        order[i] = i
        byOrder[l.order] = byOrder[l.order] or i
        names[l.name] = names[l.name] or i
    end
    for i, l in ipairs(comp.layers) do
        local index, name = string.match(l.parent or "", "^(%-?%d+):(.+)$")
        local n = tonumber(index)
        if l.parentIndex and l.parentIndex >= 0 then
            parents[i] = byOrder[l.parentIndex]
        elseif n and comp.layers[n + 1] and comp.layers[n + 1].name == name then
            parents[i] = n + 1
        elseif name then
            parents[i] = names[name]
        end
    end
    table.sort(order, function(a, b)
        if comp.layers[a].order == comp.layers[b].order then
            return a < b
        end
        return comp.layers[a].order > comp.layers[b].order
    end)
    local value = { order = order, parents = parents }
    metadata[comp] = value
    return value
end

function Pose.evaluate(layer, t)
    local k = layer.keys or {}
    local x, y = sample(k.position, t, { 0, 0 })
    local ax, ay = sample(k.anchor, t, { 0, 0 })
    local sx, sy = sample(k.scale, t, { 100, 100 })
    local rotation = sample(k.rotation, t, { 0 })
    local angle = math.rad(rotation)
    local co, si = math.cos(angle), math.sin(angle)
    local a, b, c, d = co * sx / 100, si * sx / 100, -si * sy / 100, co * sy / 100
    local cx, cy, cw, ch = sample(k.crop, t, { 0, 0, 0, 0 })
    return {
        matrix = { a, b, c, d, x - a * ax - c * ay, y - b * ax - d * ay },
        x = x,
        y = y,
        anchorX = ax,
        anchorY = ay,
        scaleX = sx,
        scaleY = sy,
        rotation = rotation,
        opacity = sample(k.opacity, t, { 100 }),
        sprite = sprite(k.sprite, t),
        cropX = cx,
        cropY = cy,
        cropW = cw,
        cropH = ch,
    }
end

function Pose.multiply(a, b)
    return multiply(a, b)
end

function Pose.resolve(c, t, outer, alpha)
    outer = outer or identity
    alpha = alpha or 100
    local layers = c.layers or {}
    if #layers == 0 then
        return {}, {}
    end
    local poses, state = {}, {}
    local cached = prepare(c)
    local parents, order = cached.parents, cached.order
    for i, l in ipairs(layers) do
        poses[i] = Pose.evaluate(l, t)
    end
    local function resolve(i)
        if state[i] then
            return state[i] == 2
        end
        state[i] = 1
        local p = poses[i]
        local parent = parents[i]
        if parent then
            if not resolve(parent) then
                state[i] = 3
                return false
            end
            p.matrix = multiply(poses[parent].matrix, p.matrix)
            p.opacity *= poses[parent].opacity / 100
        else
            p.matrix = multiply(outer, p.matrix)
            p.opacity *= alpha / 100
        end
        state[i] = 2
        return true
    end
    for i, pose in ipairs(poses) do
        pose.valid = resolve(i)
    end
    return poses, order
end

-- Native AECompWrap reduces very large elapsed values by complete durations
-- before adding the serialized loop marker.

-- Animation IDs are the original zero-based serialization order, not alphabetical order.

function Pose.findComposition(group, nameOrIndex)
    if not group then
        return nil
    end
    if type(nameOrIndex) == "string" then
        return group[nameOrIndex]
    end
    if type(nameOrIndex) ~= "number" or nameOrIndex < 0 or nameOrIndex % 1 ~= 0 then
        return nil
    end
    for _, comp in group do
        if type(comp) == "table" and comp.index == nameOrIndex then
            return comp
        end
    end
end

function Pose.loopTime(time, duration, marker)
    if duration <= 0 then
        return 0
    end
    if time >= 2 * duration then
        time = duration + time % duration
    end
    return time - duration + math.clamp(marker or 0, 0, duration)
end

function Pose.draws(comp, group, time, outer, alpha)
    local draws = {}
    local effects = {}
    local stack = {}
    local function visit(c, t, outer, alpha, depth, instancePath)
        if depth > 32 or stack[c] then
            return
        end
        stack[c] = true
        local layers = c.layers or {}
        if not c.layers then
            stack[c] = nil
            return
        end
        local poses, order = Pose.resolve(c, t, outer, alpha)
        for _, i in ipairs(order) do
            local l, p = layers[i], poses[i]
            if p.valid and p.opacity > 0 then
                if l.type == 2 and l.child and group then
                    local child = group[l.child]
                    local startTime, endTime = l.start or 0, l.endTime or 0
                    if child and t >= startTime and (endTime <= startTime or t < endTime) then
                        local ct = math.max(0, t - startTime)
                        if
                            child.duration > 0
                            and ct >= child.duration
                            and (child.marker or -1) >= 0
                        then
                            local marker = math.clamp(child.marker, 0, child.duration)
                            local span = child.duration - marker
                            ct = span > 0 and marker + (ct - child.duration) % span
                                or child.duration
                        else
                            ct = math.min(ct, child.duration)
                        end
                        visit(child, ct, p.matrix, p.opacity, depth + 1, instancePath .. "/" .. i)
                    end
                elseif l.type == 4 or l.type == 5 or string.match(l.name, "%.psi$") then
                    table.insert(effects, {
                        layer = l,
                        matrix = p.matrix,
                        opacity = p.opacity,
                        time = t,
                        key = instancePath .. ":" .. i,
                    })
                elseif
                    l.type ~= 2
                    and l.type ~= 4
                    and l.type ~= 5
                    and not string.match(l.name, "%.psi$")
                    and l.path ~= "gfx/fx/particle_fire.png"
                    and l.path ~= "gfx/fx/particle_puff.png"
                then
                    local m = p.matrix
                    table.insert(draws, {
                        name = l.name,
                        type = l.type,
                        path = l.path,
                        sprite = p.sprite,
                        a = m[1],
                        b = m[2],
                        c = m[3],
                        d = m[4],
                        tx = m[5],
                        ty = m[6],
                        opacity = p.opacity,
                        r = l.rgb and math.clamp(l.rgb[1], 0, 255) or 255,
                        g = l.rgb and math.clamp(l.rgb[2], 0, 255) or 255,
                        blue = l.rgb and math.clamp(l.rgb[3], 0, 255) or 255,
                        cropX = p.cropX,
                        cropY = p.cropY,
                        cropW = p.cropW,
                        cropH = p.cropH,
                    })
                end
            end
        end
        stack[c] = nil
    end
    visit(comp, time, outer or identity, alpha or 100, 0, comp.name or "root")
    return draws, effects
end
return Pose
