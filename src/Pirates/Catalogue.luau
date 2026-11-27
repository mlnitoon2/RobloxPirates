local Catalogue = {}
Catalogue.__index = Catalogue

function Catalogue.new(static)
    local self = setmetatable(
        { static = static, objects = {}, blueprints = {}, materials = {}, zones = {} },
        Catalogue
    )
    for _, row in ipairs(static.grid_objects) do
        local kind, body = row.data_string:match("^(%d+);([^;]+)")
        local words = string.split(body or "", " ")
        local cells = {}
        for i = 4, #words do
            local x, y = words[i]:match("^(%-?%d+),(%-?%d+)$")
            if x then
                table.insert(cells, Vector2.new(tonumber(x), tonumber(y)))
            end
        end
        self.objects[row.object_id] = {
            id = row.object_id,
            name = row.name,
            type = tonumber(kind),
            asset = words[1],
            offsetX = tonumber(words[2]) or 0,
            offsetY = tonumber(words[3]) or 0,
            cells = cells,
            bp = row.battle_points,
            color = Color3.fromRGB(109, 122, 132),
        }
    end
    for _, row in ipairs(static.blueprints) do
        self.blueprints[row.blueprint_id] = row
    end
    for _, row in ipairs(static.materials) do
        self.materials[row.material_id] = row
    end
    for _, row in ipairs(static.zones) do
        self.zones[row.id] = row
    end
    return self
end

function Catalogue:owned(data)
    local result = {}
    for _, id in ipairs(data.blueprints) do
        local bp = self.blueprints[id]
        if bp and self.objects[bp.object_id] then
            table.insert(result, bp)
        end
    end
    table.sort(result, function(a, b)
        return a.display_order < b.display_order
    end)
    return result
end
return Catalogue
