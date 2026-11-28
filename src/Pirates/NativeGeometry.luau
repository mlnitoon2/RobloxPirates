local NativeGeometry = {}

-- Native artwork origin: 384x192 logical raft diamond, with optional
-- transparent padding in the backing texture. Offset is independent of PNG size.

function NativeGeometry.raftOrigin(centerX, centerY, scale)
    return centerX - 192 * scale, centerY - 96 * scale
end

-- GridSprite::UpdateParticles compares health against constants 0.5 and
-- 0.75 in libraftpirates.so (ARM symbol at 0x5cdff0, constants at 0xa64ec0).

function NativeGeometry.particleAllowed(name, health, state)
    local threshold
    if name == "particles/raft_item_fire.psi" or name == "raft_item_fire.psi" then
        threshold = 0.5
    elseif name == "particles/raft_item_smoke.psi" or name == "raft_item_smoke.psi" then
        threshold = 0.75
    else
        return true
    end
    return state == 0 and health <= threshold
end

return NativeGeometry
