local Resources = {}
Resources.__index = Resources

local function normalize(path)
    return (string.gsub(string.gsub(path, "\\", "/"), "^%./", ""))
end

function Resources.new(data, ids)
    local lowerIds = {}
    for path, id in ids or {} do
        local key = string.lower(normalize(path)):gsub("^assets/", "")
        lowerIds[key] = id
    end
    return setmetatable({
        data = data or {},
        ids = ids or {},
        lowerIds = lowerIds,
        missing = {},
        cellCache = {},
        frameCache = {},
        rawCache = {},
        uriCache = {},
    }, Resources)
end

function Resources:image(path)
    if type(path) ~= "string" then
        return ""
    end
    path = normalize(path)
    if self.uriCache[path] then
        return self.uriCache[path]
    end
    local id = self.ids[path] or self.lowerIds[string.lower(path)]
    if id == nil then
        local alternate = path:match("%.pvr$") and path:gsub("%.pvr$", ".png")
            or path:gsub("%.png$", ".pvr")
        id = self.ids[alternate] or self.lowerIds[string.lower(alternate)]
    end
    if id == nil and path:match("^audio/") then
        local stem = string.lower(path):gsub("%.[%w]+$", "")
        for _, ext in { ".wav", ".mp3", ".ogg" } do
            id = self.lowerIds[stem .. ext]
            if id ~= nil then
                break
            end
        end
    end
    if id == nil and not path:match("%.[%w]+$") then
        local extensions = path:match("^audio/") and { ".wav", ".mp3", ".ogg" }
            or { ".png", ".pvr" }
        for _, extension in extensions do
            if
                self.ids[path .. extension] ~= nil
                or self.lowerIds[string.lower(path .. extension)] ~= nil
            then
                id = self.ids[path .. extension] or self.lowerIds[string.lower(path .. extension)]
                break
            end
        end
    end
    if id == nil then
        self.missing[path] = true
        return ""
    end
    self.missing[path] = nil
    local value = tostring(id)
    if string.match(value, "^%d+$") then
        value = "rbxassetid://" .. value
    end
    self.uriCache[path] = value
    return value
end

function Resources:cell(sheet, name)
    if type(sheet) ~= "string" or type(name) ~= "string" then
        return nil
    end
    sheet = normalize(sheet)
    if not sheet:match("%.xml$") then
        sheet ..= ".xml"
    end
    if not sheet:find("/", 1, true) then
        sheet = "xml_resources/" .. sheet
    end
    local key = sheet .. "\0" .. name
    if self.cellCache[key] then
        return self.cellCache[key]
    end
    local atlas = (self.data.atlases or {})[sheet]
    if not atlas then
        return nil
    end
    local cell = atlas.cells[name]
    if not cell then
        return nil
    end
    local result = table.clone(cell)
    result.image = result.image or atlas.image
    result = table.freeze(result)
    self.cellCache[key] = result
    return result
end

function Resources:animationFrames(sheet, name)
    if type(sheet) ~= "string" or type(name) ~= "string" then
        return {}
    end
    sheet = normalize(sheet)
    if not sheet:match("%.xml$") then
        sheet ..= ".xml"
    end
    if not sheet:find("/", 1, true) then
        sheet = "xml_resources/" .. sheet
    end
    local key = sheet .. "\0" .. name
    if self.frameCache[key] then
        return self.frameCache[key]
    end
    local atlas = (self.data.atlases or {})[sheet]
    local frames = {}
    if atlas then
        for cellName in atlas.cells do
            if cellName:sub(1, #name) == name then
                local suffix = cellName:sub(#name + 1):gsub("^_", "")
                if suffix:match("^%d+$") then
                    table.insert(frames, cellName)
                end
            end
        end
        table.sort(frames, function(a, b)
            local left = tonumber((a:sub(#name + 1):gsub("^_", "")))
            local right = tonumber((b:sub(#name + 1):gsub("^_", "")))
            if left == right then
                return a < b
            end
            return left < right
        end)
        if #frames == 0 and atlas.cells[name] then
            table.insert(frames, name)
        end
    end
    self.frameCache[key] = table.freeze(frames)
    return self.frameCache[key]
end

function Resources:raw(path, crop)
    if type(path) ~= "string" then
        return nil
    end
    path = normalize(path)
    local images = self.data.images or {}
    if not images[path] then
        if not path:match("%.[%w]+$") then
            path ..= ".png"
        end
        local alternate = path:match("%.pvr$") and path:gsub("%.pvr$", ".png")
            or path:gsub("%.png$", ".pvr")
        if not images[path] and images[alternate] then
            path = alternate
        end
    end
    if not crop and self.rawCache[path] then
        return self.rawCache[path]
    end
    local size = images[path] or { w = 0, h = 0 }
    local c = crop or {}
    local w, h = c.w or 0, c.h or 0
    if w == 0 and h == 0 then
        w, h = size.w, size.h
    end
    local x, y = c.x or 0, c.y or 0
    if x ~= x or y ~= y or w ~= w or h ~= h or x < 0 or y < 0 or w <= 0 or h <= 0 then
        return nil
    end
    x, y, w, h = math.round(x), math.round(y), math.round(w), math.round(h)
    if w <= 0 or h <= 0 or (size.w > 0 and (x + w > size.w or y + h > size.h)) then
        return nil
    end
    local result =
        { image = path, x = x, y = y, w = w, h = h, ox = x, oy = y, ow = size.w, oh = size.h }
    if not crop then
        result = table.freeze(result)
        self.rawCache[path] = result
    end
    return result
end

-- Crop a cell in its untrimmed coordinate space without stretching it.

function Resources:clipCell(cell, left, top, width, height)
    if not cell or width <= 0 or height <= 0 then
        return nil
    end
    local x, y = cell.ox or 0, cell.oy or 0
    local x1, y1 = math.max(x, left), math.max(y, top)
    local x2, y2 = math.min(x + cell.w, left + width), math.min(y + cell.h, top + height)
    if x2 <= x1 or y2 <= y1 then
        return nil
    end
    local result = table.clone(cell)
    result.x = (cell.x or 0) + x1 - x
    result.y = (cell.y or 0) + y1 - y
    result.ox, result.oy = x1, y1
    result.w, result.h = x2 - x1, y2 - y1
    return result
end

function Resources:alphaMask(path)
    if type(path) ~= "string" then
        return nil
    end
    local masks = self.data.alphaMasks
    if not masks then
        return nil
    end
    path = normalize(path)
    return masks[path]
        or masks[path:match("%.pvr$") and path:gsub("%.pvr$", ".png") or path:gsub("%.png$", ".pvr")]
end

function Resources:menu(path)
    if type(path) ~= "string" then
        return nil
    end
    path = normalize(path)
    if not path:match("%.xml$") then
        path ..= ".xml"
    end
    if not path:find("/", 1, true) then
        path = "menus/" .. path
    end
    return (self.data.menus or {})[path]
end
return Resources
