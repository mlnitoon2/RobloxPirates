local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Widgets = require(script.Parent.Widgets)
local UserInputService = game:GetService("UserInputService")
local SettingsView = {}
local SHEET = "xml_resources/rp_menu.xml"

function SettingsView.open(parent, resources, _kind, profile, _catalogue, onClose)
    local root = Widgets.frame(parent, "PirateOptions", 0, 0, 640, 400, nil, 600)
    local shade = Hydra.Canvas.modalShade(root, 599, 0.32)
    local panel = Widgets.frame(root, "Panel", 138, 60, 364, 280, Color3.fromRGB(9, 29, 35), 610)
    panel.Active = true
    local cell = resources:raw("gfx/menu/popup_bg.png")
    if cell and resources:image(cell.image) ~= "" then
        Hydra.NineSlice.new(
            panel,
            resources,
            cell,
            { left = 16, right = 16, top = 16, bottom = 16 },
            364,
            280,
            611
        )
    end
    local saved = profile.data.settings or {}
    local values = {
        music = math.clamp(tonumber(saved.music) or 100, 0, 100),
        sfx = math.clamp(tonumber(saved.sfx) or 100, 0, 100),
    }
    local connections = {}
    local closed, busy = false, false
    local sound = Hydra.SoundEngine.new(resources)
    local function text(name, value, x, y, w, h, size)
        local l = Widgets.text(panel, name, value, x, y, w, h, 630)
        l.TextColor3 = Color3.new(1, 1, 1)
        l.TextSize = size or 16
        l.TextStrokeTransparency = 0.25
        return l
    end
    local title = text("Title", "Options", 0, 8, 364, 34, 23)
    local font = resources.data.fonts.rp_font_title
    if font and resources:image(font.image) ~= "" then
        local b = Hydra.BitmapFont.new(panel, resources, font)
        b.root.Position = title.Position
        b.root.Size = title.Size
        b:draw("Options", 364, 34, 1, false, true, "CENTER", Color3.new(1, 1, 1), 635, 1, true)
        title.Visible = false
    end
    local errorLabel = text("Status", "", 8, 227, 348, 20, 12)
    local function destroy()
        if closed then
            return
        end
        closed = true
        for _, c in connections do
            c:Disconnect()
        end
        sound:destroy()
        shade:Destroy()
        root:Destroy()
        onClose()
    end
    local function save()
        if busy or closed then
            return
        end
        busy = true
        local ok, message = profile:request("gs_settings", values)
        busy = false
        if ok then
            destroy()
        else
            errorLabel.Text = tostring(message or "Could not save settings")
        end
    end
    for i, row in { { "SFX", "Sound", "sfx" }, { "Music", "Music", "music" } } do
        local channel, label, key = table.unpack(row)
        local y = 52 + (i - 1) * 82
        local amount = text(key, label, 0, y, 364, 24, 17)
        local track =
            Widgets.frame(panel, "Track", 75, y + 34, 214, 12, Color3.fromRGB(41, 76, 82), 620)
        local fill = Widgets.frame(track, "Fill", 0, 0, 0, 12, Color3.fromRGB(106, 198, 62), 621)
        local peg = Widgets.frame(track, "Peg", 0, -6, 19, 24, Color3.fromRGB(240, 215, 142), 622)
        local mute = Widgets.button(panel, "Mute" .. key, "", 12, y + 28, 52, 32, function() end)
        mute.ZIndex = 635
        local previousVolume = values[key] > 0 and values[key] or 100
        local function set(n)
            values[key] = math.clamp(math.round(n), 0, 100)
            if values[key] > 0 then
                previousVolume = values[key]
            end
            Hydra.SoundEngine.setChannelVolume(channel, values[key] / 100)
            fill.Size = UDim2.fromOffset(214 * values[key] / 100, 12)
            peg.Position = UDim2.fromOffset(214 * values[key] / 100 - 9, -6)
            amount.Text = label .. "  " .. values[key] .. "%"
            mute.Text = values[key] == 0 and "Off" or "On"
            mute.BackgroundColor3 = values[key] == 0 and Color3.fromRGB(172, 52, 40)
                or Color3.fromRGB(61, 137, 53)
        end
        mute.Activated:Connect(function()
            set(values[key] > 0 and 0 or previousVolume)
            sound:play("audio/sfx/menu_button_down.wav")
        end)
        local hit = Widgets.button(panel, "Adjust" .. key, "", 68, y + 20, 228, 43, function() end)
        hit.BackgroundTransparency = 1
        hit.ZIndex = 635
        local pointer
        local function update(input)
            set(
                (input.Position.X - track.AbsolutePosition.X)
                    / math.max(1, track.AbsoluteSize.X)
                    * 100
            )
        end
        hit.InputBegan:Connect(function(input)
            if
                input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch
            then
                pointer = input
                update(input)
            end
        end)
        table.insert(
            connections,
            UserInputService.InputChanged:Connect(function(input)
                if
                    pointer
                    and (
                        input == pointer
                        or pointer.UserInputType == Enum.UserInputType.MouseButton1
                            and input.UserInputType == Enum.UserInputType.MouseMovement
                    )
                then
                    update(input)
                end
            end)
        )
        table.insert(
            connections,
            UserInputService.InputEnded:Connect(function(input)
                if input == pointer then
                    pointer = nil
                    sound:play("audio/sfx/menu_button_down.wav")
                end
            end)
        )
        set(values[key])
    end
    local ok = Widgets.button(panel, "Save", "OK", 115, 249, 134, 28, save)
    ok.ZIndex = 640
    local cancel = Widgets.button(panel, "Close", "X", 326, 5, 32, 32, function()
        Hydra.SoundEngine.setChannelVolume("Music", (tonumber(saved.music) or 100) / 100)
        Hydra.SoundEngine.setChannelVolume("SFX", (tonumber(saved.sfx) or 100) / 100)
        destroy()
    end)
    cancel.ZIndex = 640
    return { close = destroy }
end
return SettingsView
