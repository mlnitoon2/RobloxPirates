local TileMap = {}
-- Original orthogonal TMX GIDs. Merge repeated horizontal tiles only if safe;
-- individual source rectangles preserve atlas tile boundaries.

function TileMap.mount(parent, resources, data, scale)
    scale = scale or 1
    local root = Instance.new("Frame")
    root.BackgroundTransparency = 1
    root.BorderSizePixel = 0
    root.ClipsDescendants = true
    root.Size =
        UDim2.fromOffset(data.width * data.tileWidth * scale, data.height * data.tileHeight * scale)
    root.Parent = parent
    -- A flattened map is derived from the same original TMX and atlas. It
    -- avoids filtering across separately scaled tile boundaries.
    local baked = data.bakedImage and resources:image(data.bakedImage) or ""
    if baked ~= "" then
        local map = Instance.new("ImageLabel")
        map.Name = "OriginalTMX"
        map.BackgroundTransparency = 1
        map.BorderSizePixel = 0
        map.Size = UDim2.fromScale(1, 1)
        map.Image = baked
        map.ZIndex = 206
        map.Parent = root
        return root
    end
    local image = resources:image(data.image)
    local columns = math.floor(data.imageWidth / data.tileWidth)
    for li, layer in ipairs(data.layers) do
        local group = Instance.new("Frame")
        group.Name = layer.name
        group.BackgroundTransparency = 1
        group.BorderSizePixel = 0
        group.Size = UDim2.fromScale(1, 1)
        group.Parent = root
        for i, raw in ipairs(layer.gids) do
            local gid = bit32.band(raw, 0x1fffffff)
            if gid >= data.firstGid then
                local n = gid - data.firstGid
                local sx = n % columns * data.tileWidth
                local sy = math.floor(n / columns) * data.tileHeight
                local tile = Instance.new("ImageLabel")
                tile.BackgroundTransparency = 1
                tile.BorderSizePixel = 0
                tile.Image = image
                local fx = bit32.band(raw, 0x80000000) ~= 0
                local fy = bit32.band(raw, 0x40000000) ~= 0
                local diagonal = bit32.band(raw, 0x20000000) ~= 0
                if diagonal then
                    fx, fy = fy, not fx
                    tile.Rotation = 90
                end
                tile.ImageRectOffset = Vector2.new(
                    sx + (fx and data.tileWidth or 0),
                    sy + (fy and data.tileHeight or 0)
                )
                tile.ImageRectSize = Vector2.new(
                    data.tileWidth * (fx and -1 or 1),
                    data.tileHeight * (fy and -1 or 1)
                )
                local column, row = (i - 1) % data.width, math.floor((i - 1) / data.width)
                tile.Position = UDim2.fromScale(column / data.width, row / data.height)
                -- A small overlap compensates for independently rounded GUI
                -- positions at fractional viewport scales.
                tile.Size = UDim2.new(1 / data.width, 1, 1 / data.height, 1)
                tile.ZIndex = 205 + li
                tile.Parent = group
            end
        end
    end
    return root
end
return TileMap
