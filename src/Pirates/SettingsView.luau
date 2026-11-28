local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Widgets = require(script.Parent.Widgets)
local UserInputService = game:GetService("UserInputService")
local SettingsView = {}

function SettingsView.open(parent, resources, _kind, profile, _catalogue, onClose)
    local root = Widgets.frame(parent, "PirateOptions", 0, 0, 640, 400, nil, 600)
    local shade = Hydra.Canvas.modalShade(root, 599, 0.20)
    local panel = Widgets.frame(root, "Panel", 70, 35, 500, 330, Color3.fromRGB(9, 29, 35), 610)
    panel.Active = true
    local cell = resources:raw("gfx/menu/popup_bg.png")
    if cell and resources:image(cell.image) ~= "" then
        Hydra.NineSlice.new(
            panel,
            resources,
            cell,
            { left = 16, right = 16, top = 16, bottom = 16 },
            500,
            330,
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
    local title = text("Title", "Options", 0, 8, 500, 34, 23)
    local font = resources.data.fonts.rp_font_title
    if font and resources:image(font.image) ~= "" then
        local b = Hydra.BitmapFont.new(panel, resources, font)
        b.root.Position = title.Position
        b.root.Size = title.Size
        b:draw("Options", 500, 34, 1, false, true, "CENTER", Color3.new(1, 1, 1), 635, 1, true)
        title.Visible = false
    end
    local errorLabel = text("Status", "", 8, 303, 484, 20, 12)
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
        local y = 62 + (i - 1) * 107
        local cyan = Color3.fromRGB(79, 204, 237)
        local plate =
            Widgets.frame(panel, "TitleHolder", 150, y, 200, 32, Color3.fromRGB(35, 55, 62), 620)
        local amount = text(key, string.upper(label), 150, y, 200, 32, 20)
        amount.TextColor3 = cyan
        local track =
            Widgets.frame(panel, "Track", 165, y + 56, 170, 14, Color3.fromRGB(40, 65, 78), 620)
        local fill = Widgets.frame(track, "Fill", 0, 0, 0, 14, cyan, 621)
        local peg = Widgets.frame(track, "Peg", 0, -8, 24, 30, Color3.fromRGB(195, 215, 221), 622)
        local function set(n)
            values[key] = math.clamp(math.round(n), 0, 100)
            Hydra.SoundEngine.setChannelVolume(channel, values[key] / 100)
            fill.Size = UDim2.fromOffset(170 * values[key] / 100, 14)
            peg.Position = UDim2.fromOffset(170 * values[key] / 100 - 12, -8)
            amount.Text = string.upper(label) .. "  " .. values[key] .. "%"
        end
        for _, direction in { -1, 1 } do
            local arrow = Widgets.button(
                panel,
                key .. tostring(direction),
                direction == -1 and "◀" or "▶",
                direction == -1 and 9 or 435,
                y + 33,
                56,
                56,
                function()
                    set(values[key] + direction * 10)
                    sound:play("audio/sfx/menu_button_down.wav")
                end
            )
            arrow.ZIndex = 635
            arrow.TextSize = 26
            arrow.TextColor3 = cyan
        end
        local hit = Widgets.button(panel, "Adjust" .. key, "", 149, y + 38, 202, 50, function() end)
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
    local back = Widgets.button(panel, "Back", "BACK", 175, 275, 150, 32, save)
    back.ZIndex = 640
    back.TextColor3 = Color3.fromRGB(79, 204, 237)
    return {
        close = function()
            if not closed then
                Hydra.SoundEngine.setChannelVolume("Music", (tonumber(saved.music) or 100) / 100)
                Hydra.SoundEngine.setChannelVolume("SFX", (tonumber(saved.sfx) or 100) / 100)
                destroy()
            end
        end,
    }
end
return SettingsView
