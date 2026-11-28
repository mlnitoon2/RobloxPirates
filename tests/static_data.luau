local objects = require("../src/StaticData/grid_objects")
local blueprints = require("../src/StaticData/blueprints")
local store = require("../src/StaticData/store_items")
local materials = require("../src/StaticData/materials")
local zones = require("../src/StaticData/zones")
local quests = require("../src/StaticData/quests")
local maps = require("../src/StaticData/map_collision")
local discoveries = require("../src/StaticData/discoveries")
assert(
    #objects == 41
        and #blueprints == 37
        and #store == 59
        and #materials == 12
        and #zones == 5
        and #quests == 31
        and #discoveries == 1
)
local ids = {}
for _, row in objects do
    ids[row.object_id] = true
end
for _, row in blueprints do
    assert(ids[row.object_id])
end
for _, zone in zones do
    local map = assert(maps[tostring(zone.id)])
    for _, tile in map.land do
        assert(tile >= 0 and tile < map.width * map.height)
    end
    for _, tile in map.safe do
        assert(tile >= 0 and tile < map.width * map.height)
    end
end
print("Committed static data checks passed")

-- A sprinkler occupies its ring, not the open center; the shop uses the
-- corresponding original footprint atlas cell.
local sprinkler, musket
for _, row in objects do
    if row.object_id == 4 then
        sprinkler = row
    end
    if row.object_id == 27 then
        musket = row
    end
end
local function cells(row)
    local result = {}
    for x, y in string.gmatch(row.data_string, "(%-?%d+),(%-?%d+)") do
        result[x .. ":" .. y] = true
    end
    return result
end
local ring = cells(sprinkler)
for y = 0, 2 do
    for x = 0, 2 do
        assert((ring[x .. ":" .. y] == true) == (x ~= 1 or y ~= 1))
    end
end
local cross = cells(musket)
assert(cross["1:1"] and cross["0:1"] and cross["2:1"] and not cross["0:0"])
for _, row in blueprints do
    if row.object_id == 4 then
        assert(row.footprint_index == 32)
    end
    if row.object_id == 27 then
        assert(row.footprint_index == 5)
    end
end
print("Corrected sprinkler and musket footprints passed")

local shapes = {}
for _, row in objects do
    shapes[row.object_id] = cells(row)
end
assert(shapes[2]["0:0"] and shapes[2]["0:1"] and shapes[2]["0:2"])
assert(shapes[9]["1:1"] and shapes[9]["1:0"])
assert(shapes[23]["0:0"] and shapes[23]["2:2"] and not shapes[23]["1:1"])
print("Multipart weapon footprints passed")
