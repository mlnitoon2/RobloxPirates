local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Widgets = require(script.Parent.Widgets)
local Hud = require(script.Parent.Hud)
local DaringView = {}

function DaringView.open(parent, resources, _kind, profile, catalogue, onClose)
    local root = Widgets.frame(parent, "DaringPopup", 0, 0, 640, 400, nil, 280)
    local panel = Widgets.frame(root, "DaringDialog", 108, 112, 424, 170, nil, 280)
    Hydra.NineSlice.new(
        panel,
        resources,
        resources:raw("gfx/menu/popup_bg.png"),
        { left = 16, right = 16, top = 16, bottom = 16 },
        424,
        170,
        280
    )
    local closed = false
    local function close()
        if closed then
            return
        end
        closed = true
        root:Destroy()
        onClose()
    end
    local function text(name, content, x, y, w, h, fontName)
        local font = resources.data.fonts[fontName] or resources.data.fonts.rp_font_title
        local label = Hydra.BitmapFont.new(panel, resources, font)
        label.root.Name = name
        label.root.Position = UDim2.fromOffset(x, y)
        label.root.Size = UDim2.fromOffset(w, h)
        label:draw(content, w, h, 0.9, true, true, "CENTER", Color3.new(1, 1, 1), 335, 1, true)
    end
    local data = profile.data
    local reason = data.daring_lock_reason
    local zone = catalogue.zones[data.world.zone]
    local description
    if data.world.safe then
        description = "Leave Safe Waters to fill the Daring Meter."
    elseif reason == "damage" then
        local damaged = {}
        for _, raft in data.rafts do
            local def = catalogue.objects[raft.raft_id]
            if raft.state == 2 or (raft.state == 0 and def and raft.current_bp < def.bp) then
                table.insert(damaged, (def and def.name or "Raft") .. " #" .. raft.user_raft_id)
            end
            for _, p in raft.components do
                local d = catalogue.objects[p.component_id]
                if p.state == 2 or (p.state == 0 and d and p.current_bp < d.bp) then
                    table.insert(damaged, d and d.name or "Component")
                end
            end
        end
        local more = #damaged > 3 and (" and " .. (#damaged - 3) .. " more") or ""
        description = "Repair: "
            .. table.concat(damaged, ", ", 1, math.min(3, #damaged))
            .. more
            .. "."
    elseif reason == "zone" then
        local bp = 0
        for _, raft in data.rafts do
            if raft.state == 0 then
                bp += raft.current_bp
                for _, part in raft.components do
                    if part.state == 0 then
                        bp += part.current_bp
                    end
                end
            end
        end
        description = "Your fleet: "
            .. bp
            .. " BP. Sea limit: "
            .. tostring(zone and zone.zone_max_bp or "?")
            .. " BP. Travel to a suitable sea."
    else
        description =
            "Sail in Pirate Waters to fill your Daring Meter. Claim a gold reward when it is full."
    end
    text("Title", "The Daring Meter", 12, 6, 400, 30, "rp_font_title")
    text("Description", description, 20, 38, 384, 75, "blue_highway")
    local function button(icon, caption, x, y, fn)
        local cell = resources:cell("rp_menu", icon)
        local sprite = Hydra.Sprite.new(panel, resources)
        sprite:setCell(cell)
        sprite:pose(x, y, 1, 1, 0, 1, 320)
        local w, h = cell and (cell.ow or cell.w) or 130, cell and (cell.oh or cell.h) or 38
        local g = Widgets.button(panel, "Action", "", x, y, w, h, fn)
        g.BackgroundTransparency = 1
        g.ZIndex = 330
        text("Caption", caption, x, y, w, h, "rp_font_title")
    end
    local ready = not data.world.safe
        and data.daring_paused ~= true
        and (data.daring_finish or 0) <= os.time()
        and (data.daring_level or 0) < 100
    button("btn_long_green", ready and "Advance" or "OK", 126, 118, function()
        if ready then
            local ok, message, result = profile:request("daring_advance", {})
            if not ok then
                warn("Daring:", message)
                return
            end
            text(
                "Reward",
                "+" .. tostring(result and result.gold or 0) .. " Gold",
                20,
                75,
                384,
                28,
                "rp_font_title"
            )
            local audio = Hydra.SoundEngine.new(resources)
            audio:play("audio/sfx/daring_meter.wav")
            task.delay(3, function()
                audio:destroy()
            end)
            local group = resources.data.animations["xml_bin/anim_daring_explosion.bin"]
            if group and group.daring_explosion then
                local animation = Hydra.AEAnim.new(panel, resources, group.daring_explosion, group)
                animation.origin = Vector2.new(170, 36)
                animation.z = 345
                animation.finished = function()
                    animation:destroy()
                    close()
                end
                animation:play(false)
                return
            end
        end
        close()
    end)
    return { close = close }
end
return DaringView
