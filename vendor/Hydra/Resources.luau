local Resources = {}
Resources.__index = Resources
local function normalize(path)
    return (string.gsub(string.gsub(path, "\\", "/"), "^%./", ""))
end
function Resources.new(data, ids)
    return setmetatable(
        {
            data = data or {},
            ids = ids or {},
            missing = {},
            cellCache = {},
            rawCache = {},
            uriCache = {},
        },
        Resources
    )
end
function Resources:image(path)
    if type(path) ~= "string" then
        return ""
    end
    path = normalize(path)
    if self.uriCache[path] then
        return self.uriCache[path]
    end
    local id = self.ids[path]
    if id == nil then
        self.missing[path] = true
        return ""
    end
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
function Resources:raw(path, crop)
    path = normalize(path)
    local images = self.data.images or {}
    if not images[path] then
        local alternate = string.gsub(path, "%.png$", ".pvr")
        if images[alternate] then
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
    local result =
        { image = path, x = x, y = y, w = w, h = h, ox = x, oy = y, ow = size.w, oh = size.h }
    if not crop then
        result = table.freeze(result)
        self.rawCache[path] = result
    end
    return result
end
function Resources:menu(path)
    return (self.data.menus or {})[normalize(path)]
end
return Resources
