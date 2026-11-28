local Overlay = require("../src/Generated/ResourceOverlay")
local original = { image = "native.png", cells = { frame_001 = { w = 3 }, frame_002 = { w = 4 } } }
local primary = { image = "primary.png", cells = { frame_001 = { w = 10 } } }
local atlas = Overlay.atlas(primary, original)
assert(atlas.cells.frame_001.w == 10)
assert(atlas.cells.frame_002.w == 4 and atlas.cells.frame_002.image == "native.png")
assert(original.cells.frame_002.image == nil)
local count = 0
for _ in atlas.cells do
    count += 1
end
assert(count == 2)
print("Merged atlas enumeration and image ownership passed")
