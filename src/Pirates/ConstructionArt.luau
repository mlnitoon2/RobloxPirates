-- Retail PerimeterWallSprite::AddBalloons uses the build_complete pack,
-- randomized red/blue/green/yellow balloons and geometry-relative placement.
local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Geometry = require(script.Parent.NativeGeometry)
local ConstructionArt = {}
ConstructionArt.__index = ConstructionArt
local colors = { "red", "blue", "green", "yellow" }
local RISE_DELAY = 0.5
local RISE_SPEED = 100
local MAX_BALLOONS = 24

function ConstructionArt.new(parent, resources)
    return setmetatable(
        { parent = parent, resources = resources, states = {}, active = {} },
        ConstructionArt
    )
end

function ConstructionArt:begin()
    self.seen = {}
end

local function remove(self, id)
    local cluster = self.active[id]
    if cluster then
        self.active[id] = nil
        for _, item in cluster.items do
            item.anim:destroy()
        end
        if cluster.tick then
            cluster.tick:Disconnect()
        end
    end
end

local function sound(resources)
    -- A pop composition lasts 0.267s; its original WAV lasts 0.760s.
    -- Leave the one-shot owned by SoundService, not the short-lived AEAnim.
    local engine = Hydra.SoundEngine.new(resources)
    engine:play("audio/sfx/balloon_pop.wav", false, 0.8)
    engine:destroy()
end

local function pose(cluster, item)
    local a = item.anim
    local scale = cluster.scale
    local p = cluster.ocean:WorldToScreen(cluster.anchor + Vector2.new(item.x, item.y))
    a.scale = scale
    a.origin = p - Vector2.new(a.comp.width * scale / 2, (a.comp.height / 2 + item.rise) * scale)
    a.z = cluster.z + item.depth
    a:seek(a.time)
end

local function makeCluster(self, id, group, cells, anchor, ocean, scale, z, status)
    local rng = Random.new()
    local points = Geometry.balloonAnchors(cells, MAX_BALLOONS)
    local cluster =
        { items = {}, anchor = anchor, ocean = ocean, scale = scale, z = z, status = status, elapsed = 0 }
    self.active[id] = cluster
    for i, point in points do
        local color = colors[rng:NextInteger(1, #colors)]
        if group[color .. "_intro"] then
            local a = Hydra.AEAnim.new(self.parent, self.resources, group[color .. "_intro"], group)
            local item = {
                anim = a,
                color = color,
                x = point[1],
                y = point[2],
                depth = (i - 1) % 8,
                rise = 0,
                duration = rng:NextNumber(1, 1.5),
                delay = rng:NextNumber(0, 0.35),
                phase = "intro",
            }
            table.insert(cluster.items, item)
            a:setMuted(true)
            pose(cluster, item)
            a.finished = function()
                if self.active[id] ~= cluster then
                    return
                end
                a.finished = nil
                if item.phase == "intro" then
                    item.phase = "idle"
                    a:setAnimation(color .. "_idle")
                    a:play(true)
                elseif item.phase == "pop" then
                    item.phase = "done"
                    a:destroy()
                end
            end
            a:play(false)
        end
    end
    cluster.tick = require(game:GetService("ReplicatedStorage").Hydra.FrameScheduler).connect(
        function(dt)
            if self.active[id] ~= cluster then
                return
            end
            if cluster.status ~= "complete" then
                return
            end
            cluster.elapsed += dt
            local alive = false
            for _, item in cluster.items do
                if item.phase == "done" then
                    continue
                end
                alive = true
                local t = cluster.elapsed - RISE_DELAY - item.delay
                if t >= 0 and item.phase ~= "pop" then
                    if item.phase ~= "float" then
                        item.phase = "float"
                        item.anim.finished = nil
                        item.anim:setAnimation(item.color .. "_float")
                        item.anim:play(true)
                    end
                    item.rise = math.min(t, item.duration) * RISE_SPEED
                    if t >= item.duration then
                        item.phase = "pop"
                        item.anim:setAnimation(item.color .. "_pop")
                        item.anim.finished = function()
                            item.phase = "done"
                            item.anim:destroy()
                        end
                        item.anim:play(false)
                        -- Limit the cluster to one full pop sample rather than
                        -- stacking dozens of identical high-gain sounds.
                        if not cluster.popped then
                            cluster.popped = true
                            sound(self.resources)
                        end
                    end
                end
                if item.phase ~= "done" then
                    pose(cluster, item)
                end
            end
            if not alive then
                remove(self, id)
            end
        end
    )
    return cluster
end

function ConstructionArt:draw(id, state, finish, anchor, ocean, cells, scale, z)
    self.seen[id] = true
    local status = state == 1 and ((finish or 0) > os.time() and "building" or "ready")
        or state == 0 and "complete"
        or "other"
    local previous = self.states[id]
    self.states[id] = status
    local group = (self.resources.data.animations or {})["xml_bin/anim_build_complete.bin"]
    if not group then
        return
    end
    local cluster = self.active[id]
    if status ~= previous then
        if status == "ready" then
            remove(self, id)
            cluster = makeCluster(self, id, group, cells, anchor, ocean, scale, z, status)
        elseif status == "complete" and (previous == "building" or previous == "ready") then
            cluster = cluster or makeCluster(
                self,
                id,
                group,
                cells,
                anchor,
                ocean,
                scale,
                z,
                status
            )
            cluster.status = "complete"
            cluster.elapsed = 0
        else
            remove(self, id)
            cluster = nil
        end
    end
    if cluster then
        cluster.anchor, cluster.ocean, cluster.scale, cluster.z = anchor, ocean, scale, z
        for _, item in cluster.items do
            if item.phase ~= "done" then
                pose(cluster, item)
            end
        end
    end
end

function ConstructionArt:finish()
    for id in self.states do
        if not self.seen[id] then
            remove(self, id)
            self.states[id] = nil
        end
    end
end

function ConstructionArt:destroy()
    for id in self.active do
        remove(self, id)
    end
    table.clear(self.states)
end
return ConstructionArt
