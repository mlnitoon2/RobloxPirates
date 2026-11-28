-- Retail build-complete balloon compositions, anchored to the raft grid.
local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local ConstructionArt = {}
ConstructionArt.__index = ConstructionArt

function ConstructionArt.new(parent, resources)
    return setmetatable(
        { parent = parent, resources = resources, states = {}, active = {} },
        ConstructionArt
    )
end

function ConstructionArt:begin()
    self.seen = {}
end

function ConstructionArt:draw(id, state, finish, center, scale, z)
    self.seen[id] = true
    local status = state == 1 and ((finish or 0) > os.time() and "yellow" or "green")
        or state == 0 and "complete"
        or "other"
    local previous = self.states[id]
    self.states[id] = status
    local group = (self.resources.data.animations or {})["xml_bin/anim_build_complete.bin"]
    if not group then
        return
    end
    local a = self.active[id]
    local function remove()
        if a then
            a:destroy()
            self.active[id] = nil
        end
    end
    if status ~= previous then
        remove()
        local name
        if status == "yellow" or status == "green" then
            name = status .. "_intro"
        elseif status == "complete" and (previous == "yellow" or previous == "green") then
            name = "green_pop"
        end
        if name and group[name] then
            a = Hydra.AEAnim.new(self.parent, self.resources, group[name], group)
            self.active[id] = a
            local item = a
            a.finished = function()
                if self.active[id] ~= item then
                    return
                end
                item.finished = nil
                if status == "complete" then
                    item:destroy()
                    self.active[id] = nil
                elseif group[status .. "_idle"] then
                    item:setAnimation(status .. "_idle")
                    item:play(true)
                end
            end
            a:play(false)
        else
            a = nil
        end
    end
    if a and not a.destroyed then
        a.scale = scale
        a.origin = center - Vector2.new(a.comp.width * scale / 2, a.comp.height * scale / 2)
        a.z = z
        a:seek(a.time)
    end
end

function ConstructionArt:finish()
    for id in self.states do
        if not self.seen[id] then
            local a = self.active[id]
            if a then
                a:destroy()
                self.active[id] = nil
            end
            self.states[id] = nil
        end
    end
end

function ConstructionArt:destroy()
    for _, a in self.active do
        a:destroy()
    end
    table.clear(self.active)
    table.clear(self.states)
end
return ConstructionArt
