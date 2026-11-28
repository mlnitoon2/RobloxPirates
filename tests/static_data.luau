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
        and #quests == 40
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
