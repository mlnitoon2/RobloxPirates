local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Raft = require(script.Parent.Raft)
local RaftRenderer = require(script.Parent.RaftRenderer)
local OceanView = require(script.Parent.OceanView)
local Widgets = require(script.Parent.Widgets)

-- Original APK sound paths. Explicit combat cues cover incomplete animation events.
local weaponSounds = {
    [2] = "gunwall_cannon_04.wav",
    [4] = "pain_sprinkler_hiss_01.wav",
    [6] = "robot_slash.wav",
    [7] = "explosion_02.wav",
    [8] = "buckshot_billy_musket_fire_01.wav",
    [9] = "blimeybb_back_firing_01.wav",
    [10] = "mcdagger_knife_motion_01.wav",
    [11] = "Sound174_chainshot.wav",
    [17] = "Sound412_holly.wav",
    [19] = "blimeybb_back_firing_01.wav",
    [20] = "gunwall_cannon_04.wav",
    [22] = "buccaneer_bazooka_cannon_01.wav",
    [23] = "mow_the_man_down_lawnmower1a.wav",
    [24] = "flogging_finnigann_whip_01.wav",
    [26] = "deadmans_tale_coffin_open_cannons_01.wav",
    [27] = "Monster Musket1a.wav",
    [32] = "gong_show_gong.wav",
    [35] = "Jade Twins1.wav",
    [36] = "Dragon Blaster1a.wav",
    [37] = "Sound422_dragon_fist.wav",
}
local BattleRafts = {}
BattleRafts.__index = BattleRafts

function BattleRafts.new(parent, resources, catalogue, centerX)
    local root = Widgets.frame(parent, "RaftScene", centerX - 153, 55, 306, 280, nil, 201)
    root.ClipsDescendants = true
    local ocean = OceanView.new(19)
    ocean.position = Vector2.new(153, 142)
    ocean.offset = Vector2.new(2.5, 2.5)
    ocean.zoom = 0.96

    return setmetatable({
        root = root,
        resources = resources,
        catalogue = catalogue,
        ocean = ocean,
        renderer = RaftRenderer.new(root, resources, 200),
        damageEffects = {},
        sound = Hydra.SoundEngine.new(resources),
    }, BattleRafts)
end

function BattleRafts:show(player, id)
    local row = player and player.rafts[id]
    self.row = row
    self.root.Visible = row ~= nil
    if not row then
        return
    end

    local raft = Raft.new(row.id, Vector2.zero, row.bp)
    raft.definition = self.catalogue.objects[row.type]
    raft.state = row.state

    for _, part in row.components do
        local definition = self.catalogue.objects[part.type]
        if not definition then
            continue
        end
        if part.flipped == 1 then
            definition = table.clone(definition)
            definition.cells = {}
            for _, cell in self.catalogue.objects[part.type].cells do
                table.insert(definition.cells, Vector2.new(cell.Y, cell.X))
            end
        end
        local position = Vector2.new(part.x or 0, part.y or 0)
        raft.components[part.id] = {
            id = part.id,
            definition = definition,
            position = position,
            bp = part.bp,
            state = part.state,
            finish_at = part.finish_at,
            flipped = part.flipped,
        }
    end

    -- IDs may repeat across players; each side owns a separate renderer.
    if self.lastId ~= id then
        self.renderer:destroy()
        self.lastId = id
    end
    self.renderer:draw(raft, self.ocean)
end

function BattleRafts:fire(componentId)
    self.renderer:playAttack(componentId)
    local selected
    for _, part in (self.row and self.row.components or {}) do
        if
            (part.state == 0 or part.id == componentId)
            and (not componentId or part.id == componentId)
        then
            if not selected or part.id < selected.id then
                selected = part
            end
        end
    end
    if selected then
        self.sound:play(
            "audio/sfx/" .. (weaponSounds[selected.type] or "explosion_02.wav"),
            false,
            0.8
        )
    elseif componentId then
        self.sound:play("audio/sfx/explosion_02.wav", false, 0.7)
    end
end

function BattleRafts:showDamage(changes)
    local hitPlayed = false
    for _, change in changes or {} do
        if change.raft ~= self.lastId then
            continue
        end
        local point = self.ocean:WorldToScreen(Vector2.new(change.x or 2.5, change.y or 2.5))
        local label = Widgets.text(
            self.root,
            "Damage",
            "-" .. change.amount,
            point.X - 45,
            point.Y - 25,
            90,
            24,
            390
        )
        label.TextColor3 = Color3.fromRGB(255, 82, 55)
        label.TextStrokeTransparency = 0.2
        local effect =
            { label = label, point = point, time = 0, duration = change.component and 0.5 or 1.5 }
        local group = (self.resources.data.animations or {})["xml_bin/anim_explosion.bin"]
        local comp = group and group.explosion
        if not hitPlayed then
            hitPlayed = true
            self.sound:play(
                change.destroyed and "audio/sfx/explosion_01.wav" or "audio/sfx/explosion_02.wav",
                false,
                0.65
            )
        end
        if change.destroyed and comp then
            effect.anim = Hydra.AEAnim.new(self.root, self.resources, comp, group)
            effect.anim.scale = change.component and 0.4 or 0.8
            effect.anim.origin = point
                - Vector2.new(comp.width, comp.height) * effect.anim.scale / 2
            effect.anim.z = 380
            effect.anim:play(false)
        end
        table.insert(self.damageEffects, effect)
    end
end

function BattleRafts:tickDamage(dt)
    for i = #self.damageEffects, 1, -1 do
        local effect = self.damageEffects[i]
        effect.time += dt
        local t = math.clamp(effect.time / effect.duration, 0, 1)
        effect.label.Position = UDim2.fromOffset(effect.point.X - 45, effect.point.Y - 25 - t * 30)
        effect.label.TextTransparency = t
        effect.label.TextStrokeTransparency = 0.2 + t * 0.8
        if t >= 1 then
            effect.label:Destroy()
            if effect.anim then
                effect.anim:destroy()
            end
            table.remove(self.damageEffects, i)
        end
    end
end

function BattleRafts:destroy()
    for _, effect in self.damageEffects do
        effect.label:Destroy()
        if effect.anim then
            effect.anim:destroy()
        end
    end
    table.clear(self.damageEffects)
    self.renderer:destroy()
    self.sound:destroy()
    self.root:Destroy()
end

return BattleRafts
