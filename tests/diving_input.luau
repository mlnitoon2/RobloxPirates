local DivingGame = require("../src/Pirates/DivingGame")
local dive = setmetatable({ duration = 20 }, DivingGame)
dive:Reset()
dive:touchDown(250, 350)
assert(dive.direction == -1 and dive.pressed)
dive:tick(0.1)
assert(dive.targetX == 302)
dive:touchDrag(390, 150)
assert(dive.direction == 0 and dive.targetX == 390)
dive:touchDrag(390, 350)
assert(dive.direction == 1)
dive:touchCancel()
assert(dive.direction == 0 and not dive.pressed)
dive:touchUp(250, 350)
assert(dive.targetX == 345)
dive:touchDown(320, 350)
dive:touchUp(320, 350)
assert(dive.finished and not dive.confirmed)
dive:touchUp(320, 350)
assert(dive.confirmed)
print("Native diving touch, drag and finish confirmation passed")

local mineDive = setmetatable({ duration = 20 }, DivingGame)
mineDive:Reset()
mineDive.items = { { kind = "Mine", x = mineDive.x, y = mineDive.y + mineDive.speed * 0.1 } }
mineDive:tick(0.1)
assert(mineDive.finished and mineDive.mineHit and #mineDive.items == 0)
local time = mineDive.elapsed
mineDive:tick(0.1)
assert(mineDive.elapsed == time)
mineDive:touchUp(320, 350)
assert(mineDive.confirmed)
print("Mine collision and finish transition passed")

local spawns = setmetatable(
    {
        duration = 20,
        rng = {
            NextInteger = function(_, lo, hi)
                return lo
            end,
        },
    },
    DivingGame
)
spawns:Reset()
spawns.shape = 2
spawns:NextShape()
assert(#spawns.items == 2 and spawns.items[1].kind == "Gear" and spawns.items[2].kind == "Mine")
assert(math.abs(spawns.items[1].x - spawns.items[2].x) >= 40)
spawns:NextShape()
assert(#spawns.items == 3 and math.abs(spawns.items[3].x - spawns.items[2].x) >= 40)
print("Gear and mine separation passed")
