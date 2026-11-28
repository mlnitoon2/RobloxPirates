local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Widgets = require(script.Parent.Widgets)
local SettingsView = {}
local sheet = "xml_resources/rp_menu.xml"

function SettingsView.open(parent, resources, _kind, profile, _catalogue, onClose)
    local frame = Widgets.frame(parent, "Options", 0, 0, 640, 400, nil, 200)
    local shade = Widgets.frame(frame, "Shade", 0, 0, 640, 400, Color3.new(0, 0, 0), 200)
    shade.BackgroundTransparency = 1
    local panel = Widgets.frame(frame, "Panel", 130, 88, 380, 224, nil, 210)
    local cell = resources:raw("gfx/menu/popup_bg.png")
    Hydra.NineSlice.new(
        panel,
        resources,
        cell,
        { left = 16, right = 16, top = 16, bottom = 16 },
        380,
        224,
        210
    )
    local closed = false
    local values = table.clone(profile.data.settings or { music = 100, sfx = 100 })
    local saving = false
    local function close()
        if closed or saving then
            return
        end
        saving = true
        local ok, message = profile:request("gs_settings", values)
        saving = false
        if not ok then
            warn("Settings save failed:", message)
            return
        end
        closed = true
        frame:Destroy()
        onClose()
    end
    local function icon(name, x, y, scale)
        local s = Hydra.Sprite.new(panel, resources)
        s:setCell(resources:cell(sheet, name))
        s:pose(x, y, scale, scale, 0, 1, 230)
        return s
    end
    local function text(value, x, y, w, h)
        local font = resources.data.fonts.rp_font_title
        if font and resources:image(font.image) ~= "" then
            local label = Hydra.BitmapFont.new(panel, resources, font)
            label.root.Position = UDim2.fromOffset(x, y)
            label.root.Size = UDim2.fromOffset(w, h)
            label:draw(value, w, h, 0.75, false, true, "CENTER", Color3.new(1, 1, 1), 235, 1, true)
        else
            Widgets.text(panel, "Label", value, x, y, w, h, 235)
        end
    end
    local function hit(x, y, w, h, callback)
        local t = Instance.new("TextButton")
        t.Text = ""
        t.BackgroundTransparency = 1
        t.Size = UDim2.fromOffset(w, h)
        t.Position = UDim2.fromOffset(x, y)
        t.ZIndex = 240
        t.Parent = panel
        t.Activated:Connect(callback)
        return t
    end
    text("Options", 20, 4, 340, 28)
    for i, kind in { "SFX", "Music" } do
        local y = 36 + (i - 1) * 72
        text(kind == "SFX" and "Sound" or "Music", 65, y, 250, 25)
        local speaker = icon("rp_sound_on", 12, y + 14, 0.65)
        local rail =
            Widgets.frame(panel, "VolumeTrack", 93, y + 38, 194, 8, Color3.fromRGB(66, 54, 43), 225)
        local fill = Widgets.frame(rail, "Volume", 0, 0, 194, 8, Color3.fromRGB(247, 203, 95), 226)
        local peg = icon("battle_slider_arrow", 90, y + 29, 0.8)
        local function redraw()
            local value = Hydra.SoundEngine.getChannelVolume(kind)
            fill.Size = UDim2.fromOffset(194 * value, 8)
            peg:pose(93 + 194 * value - 13, y + 29, 0.8, 0.8, 0, 1, 230)
            speaker:setCell(resources:cell(sheet, value > 0 and "rp_sound_on" or "rp_sound_off"))
            speaker:pose(12, y + 14, 0.65, 0.65, 0, 1, 230)
        end
        local function set(value)
            value = math.clamp(value, 0, 1)
            values[kind == "Music" and "music" or "sfx"] = math.round(value * 100)
            Hydra.SoundEngine.setChannelVolume(kind, value)
            redraw()
        end
        local slider = hit(87, y + 25, 206, 35, function() end)
        slider.InputBegan:Connect(function(input)
            if
                input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch
            then
                set((input.Position.X - rail.AbsolutePosition.X) / math.max(1, rail.AbsoluteSize.X))
            end
        end)
        hit(12, y + 14, 60, 48, function()
            set(Hydra.SoundEngine.getChannelVolume(kind) > 0 and 0 or 1)
        end)
        redraw()
    end
    icon("btn_return", 158, 174, 1)
    text("Save", 75, 178, 100, 32)
    hit(145, 168, 90, 56, close)
    return { close = close }
end
return SettingsView
