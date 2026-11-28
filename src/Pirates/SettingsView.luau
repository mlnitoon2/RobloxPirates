local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Widgets = require(script.Parent.Widgets)
local UserInputService = game:GetService("UserInputService")
local SettingsView = {}

function SettingsView.open(parent, resources, _kind, profile, _catalogue, onClose)
    local root = Widgets.frame(parent, "Options", 0, 0, 640, 400, nil, 300)
    local panel = Widgets.frame(root, "Panel", 130, 74, 380, 252, Color3.fromRGB(12, 32, 34), 310)
    local cell = resources:raw("gfx/menu/popup_bg.png")
    if cell and resources:image(cell.image) ~= "" then
        Hydra.NineSlice.new(
            panel,
            resources,
            cell,
            { left = 16, right = 16, top = 16, bottom = 16 },
            380,
            252,
            311
        )
    end
    local values = table.clone(profile.data.settings or { music = 100, sfx = 100 })
    local closed, saving = false, false
    local function label(name, text, x, y, w, h)
        local l = Widgets.text(panel, name, text, x, y, w, h, 325)
        l.TextColor3 = Color3.fromRGB(233, 245, 247)
        l.Font = Enum.Font.SourceSansBold
        return l
    end
    local function close()
        if closed or saving then
            return
        end
        saving = true
        local ok, message = profile:request("gs_settings", values)
        saving = false
        if not ok then
            warn("Settings:", message)
            return
        end
        closed = true
        root:Destroy()
        onClose()
    end
    label("Title", "OPTIONS", 0, 5, 380, 32).TextSize = 22
    local connections = {}
    for i, kind in { "SFX", "Music" } do
        local key = kind == "SFX" and "sfx" or "music"
        local y = 48 + (i - 1) * 80
        local amount = label(kind, "", 0, y, 380, 24)
        local track =
            Widgets.frame(panel, "Slider", 80, y + 36, 220, 10, Color3.fromRGB(69, 84, 88), 320)
        local fill = Widgets.frame(track, "Fill", 0, 0, 0, 10, Color3.fromRGB(64, 205, 220), 321)
        local peg = Widgets.frame(track, "Peg", 0, -6, 16, 22, Color3.fromRGB(246, 214, 132), 323)
        local function set(n)
            values[key] = math.clamp(math.round(n), 0, 100)
            Hydra.SoundEngine.setChannelVolume(kind, values[key] / 100)
            fill.Size = UDim2.fromOffset(220 * values[key] / 100, 10)
            peg.Position = UDim2.fromOffset(220 * values[key] / 100 - 8, -6)
            amount.Text = (key == "sfx" and "SOUND" or "MUSIC") .. "  " .. values[key] .. "%"
        end
        local function button(text, x, fn)
            local b = Widgets.button(panel, text, text, x, y + 22, 38, 36, fn)
            b.ZIndex = 330
        end
        button("-", 25, function()
            set(values[key] - 10)
        end)
        button("+", 317, function()
            set(values[key] + 10)
        end)
        local hit = Widgets.button(panel, "SliderTouch", "", 70, y + 20, 240, 40, function() end)
        hit.BackgroundTransparency = 1
        hit.ZIndex = 330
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
                        or (
                            pointer.UserInputType == Enum.UserInputType.MouseButton1
                            and input.UserInputType == Enum.UserInputType.MouseMovement
                        )
                    )
                then
                    update(input)
                end
            end)
        )
        table.insert(
            connections,
            UserInputService.InputEnded:Connect(function(input)
                if pointer == input then
                    pointer = nil
                end
            end)
        )
        set(values[key])
    end
    local save = Widgets.button(panel, "Save", "Save", 135, 213, 110, 31, close)
    save.ZIndex = 330
    root.Destroying:Connect(function()
        for _, c in connections do
            c:Disconnect()
        end
    end)
    return { close = close }
end
return SettingsView
