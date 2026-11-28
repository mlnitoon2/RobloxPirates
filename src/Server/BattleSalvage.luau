-- Reconstructed wreck salvage. Only objects operational at match start and
-- destroyed in this match count. No premium currency or purchased consumables.
local Salvage = {}
local MAX_BALANCE = 2147483647
local allowed = {
    ["1"] = true,
    ["2"] = true,
    ["3"] = true,
    ["5"] = true,
    ["6"] = true,
    ["7"] = true,
    ["8"] = true,
    ["10"] = true,
}

function Salvage.capture(rafts)
    local initial = {}
    for _, raft in rafts do
        if raft.raft_id ~= 1 and raft.raft_id ~= 41 and raft.state == 0 and raft.current_bp > 0 then
            local row = { base = true, parts = {} }
            initial[raft.user_raft_id] = row
            for _, part in raft.components or {} do
                if part.state == 0 and part.current_bp > 0 then
                    row.parts[part.user_raft_component_id] = true
                end
            end
        end
    end
    return initial
end

function Salvage.calculate(initial, rafts, blueprints, wallet)
    local recipes = {}
    for _, bp in blueprints do
        if not recipes[bp.object_id] or bp.depricated == 0 then
            recipes[bp.object_id] = bp
        end
    end
    local grants = {}
    local function add(id, n)
        if allowed[id] then
            grants[id] =
                math.min((grants[id] or 0) + n, 250, math.max(0, MAX_BALANCE - (wallet[id] or 0)))
        end
    end
    local function recover(typeId)
        local bp = recipes[typeId]
        local recovered = false
        if bp then
            for i = 1, 4 do
                local id = tostring(bp["material_" .. i])
                local n = bp["material_" .. i .. "_amount"] or 0
                if allowed[id] and n > 0 then
                    add(id, math.clamp(math.floor(n * 0.15), 1, 30))
                    recovered = true
                end
            end
        end
        if not recovered then
            add("1", 2)
        end
    end
    for _, raft in rafts do
        local old = initial[raft.user_raft_id]
        if old then
            if raft.state == 2 or raft.current_bp <= 0 then
                recover(raft.raft_id)
            end
            for _, part in raft.components or {} do
                if
                    old.parts[part.user_raft_component_id] and (
                        part.state == 2 or part.current_bp <= 0
                    )
                then
                    recover(part.component_id)
                end
            end
        end
    end
    for id, n in grants do
        if n <= 0 then
            grants[id] = nil
        end
    end
    return grants
end

function Salvage.retreatFee(wallet)
    return math.min(10, math.max(0, wallet["4"] or 0))
end
return Salvage
