-- Multipart weapon compositions recovered from the APK. The burners occupy
-- the two outer cells of the Buddha's reconstructed three-cell footprint.
local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local WeaponArt = {}

function WeaponArt.create(parent, resources, id)
    local result = {}
    if id == 2 then
        for index = 1, 2 do
            local group = resources.data.animations[string.format(
                "xml_bin/anim_boom_buddha_burner%02d.bin",
                index
            )]
            if group and group.idle then
                local a = Hydra.AEAnim.new(parent, resources, group.idle, group)
                a:setMuted(true)
                a:play(true)
                result[index] = a
            end
        end
    end
    return result
end

function WeaponArt.pose(parts, main, ocean, center, flipped, preview)
    for index, part in parts do
        local side = index == 1 and -1 or 1
        local offset = ocean:WorldToScreen(flipped and Vector2.new(side, 0) or Vector2.new(0, side))
            - ocean:WorldToScreen(Vector2.zero)
        local p = center + offset
        part.scale = main.scale
        part.hflip = main.hflip
        part.tint = main.tint
        part.origin = p
            - Vector2.new(
                part.comp.width * part.scale / 2,
                part.comp.height * part.scale / 2 + 24 * part.scale
            )
        part.z = math.max(1, main.z + side)
        part.zSpan = main.zSpan
        if preview then
            part:seek(0)
        else
            part:seek(part.time)
        end
    end
end

function WeaponArt.attack(parts)
    for _, part in parts do
        if part:hasAnimation("attack") then
            part:setAnimation("attack")
            part:setMuted(false)
            part.finished = function()
                part.finished = nil
                part:setMuted(true)
                part:setAnimation("idle")
                part:play(true)
            end
            part:play(false)
        end
    end
end

function WeaponArt.destroy(parts)
    for _, part in parts or {} do
        part:destroy()
    end
end

return WeaponArt
