local Geometry = require("../src/Pirates/NativeGeometry")
local x, y = Geometry.raftOrigin(320, 200, 0.5)
assert(x == 224 and y == 152)
assert(not Geometry.particleAllowed("particles/raft_item_fire.psi", 1, 0))
assert(not Geometry.particleAllowed("particles/raft_item_smoke.psi", 1, 0))
assert(Geometry.particleAllowed("particles/raft_item_smoke.psi", 0.75, 0))
assert(not Geometry.particleAllowed("particles/raft_item_fire.psi", 0.51, 0))
assert(Geometry.particleAllowed("particles/raft_item_fire.psi", 0.5, 0))
assert(not Geometry.particleAllowed("particles/raft_item_fire.psi", 0.1, 1))
assert(Geometry.particleAllowed("particles/water_splash.psi", 1, 0))
print("Native raft origin and damage particle gates passed")

local function footprint(points)
    local cells = {}
    for _, p in points do
        table.insert(cells, { X = p[1], Y = p[2] })
    end
    return Geometry.footprintSegments(cells)
end
local function perimeter(segments)
    local length = 0
    for _, e in segments do
        length += math.abs(e[3] - e[1]) + math.abs(e[4] - e[2])
    end
    return length
end
local filled, hollow = {}, {}
for y = 0, 2 do
    for x = 0, 2 do
        table.insert(filled, { x, y })
        if x ~= 1 or y ~= 1 then
            table.insert(hollow, { x, y })
        end
    end
end
local solid = footprint(filled)
local ring = footprint(hollow)
assert(#solid == 4 and perimeter(solid) == 12)
assert(#ring == 8 and perimeter(ring) == 16)
local twins = footprint({ { 0, 0 }, { 2, 0 } })
assert(#twins == 8 and perimeter(twins) == 8)
local flipped = footprint({ { 0, 0 }, { 0, 1 }, { 0, 2 } })
assert(#flipped == 4 and perimeter(flipped) == 8)
print("Solid, hollow, disconnected and rotated footprint contours passed")

local cx, cy = Geometry.footprintCenter({ { X = 0, Y = 0 }, { X = 0, Y = 1 } })
assert(cx == 0 and cy == 0.5)
cx, cy = Geometry.footprintCenter({ { X = 0, Y = 0 }, { X = 2, Y = 2 } })
assert(cx == 1 and cy == 1)
assert(
    Geometry.backAnimationPath("xml_bin/anim_pain_sprinkler_front.bin")
        == "xml_bin/anim_pain_sprinkler_back.bin"
)
assert(
    Geometry.backAnimationPath("xml_bin/anim_mow_the_man_down.bin")
        == "xml_bin/anim_mow_the_man_down_back.bin"
)
print("Centered placement anchors and complementary animation paths passed")

assert(Geometry.timeString(570) == "9 minutes and 30 seconds")
assert(Geometry.timeString(61) == "1 minute and 1 second")
assert(Geometry.timeString(0) == "Ready")
print("Readable construction countdowns passed")

assert(Geometry.fighter(2) and Geometry.fighter(6) and Geometry.fighter(38))
assert(not Geometry.fighter(3) and not Geometry.fighter(13) and not Geometry.fighter(41))
local idle = { name = "idle full" }
assert(Geometry.idleComposition({ attack = { name = "attack" }, ["idle full"] = idle }) == idle)
assert(Geometry.idleComposition({ attack = { name = "attack" } }) == nil)
assert(Geometry.idleComposition({ idle = idle, ["idle front"] = {} }) == idle)
print("Fighter classification and idle-only animation selection passed")

local Salvage = require("../src/Server/BattleSalvage")
local wreck = {
    {
        user_raft_id = 1,
        raft_id = 5,
        state = 0,
        current_bp = 100,
        components = {
            { user_raft_component_id = 2, component_id = 6, state = 0, current_bp = 100 },
            { user_raft_component_id = 3, component_id = 6, state = 2, current_bp = 0 },
        },
    },
}
local initial = Salvage.capture(wreck)
local recipes = {
    {
        object_id = 6,
        depricated = 0,
        material_1 = 2,
        material_1_amount = 100,
        material_2 = 11,
        material_2_amount = 100,
    },
}
assert(next(Salvage.calculate(initial, wreck, recipes, {})) == nil)
wreck[1].components[1].state = 2
wreck[1].components[1].current_bp = 0
local loot = Salvage.calculate(initial, wreck, recipes, {})
assert(loot["2"] == 15 and loot["11"] == nil)
assert(Salvage.calculate(initial, wreck, recipes, { ["2"] = 2147483640 })["2"] == 7)
assert(Salvage.retreatFee({ ["4"] = 3 }) == 3 and Salvage.retreatFee({ ["4"] = 100 }) == 10)
print("Newly destroyed equipment salvage and retreat fee passed")

local anchors = Geometry.balloonAnchors({ { X = 0, Y = 0 } }, 24)
assert(#anchors == 8)
for _, p in anchors do
    assert(math.abs(p[1]) == 0.5 or math.abs(p[2]) == 0.5)
end
local function balloonCells(points)
    local cells = {}
    for _, p in points do
        table.insert(cells, { X = p[1], Y = p[2] })
    end
    return cells
end
assert(#Geometry.balloonAnchors(balloonCells(filled), 24) == 8)
assert(#Geometry.balloonAnchors(balloonCells(hollow), 24) == 16)
assert(#Geometry.balloonAnchors(balloonCells(hollow), 6) == 6)
print("Perimeter balloon anchors passed")
