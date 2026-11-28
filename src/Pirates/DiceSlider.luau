local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Hydra = require(ReplicatedStorage.Hydra)
local Widgets = require(script.Parent.Widgets)

local DiceSlider = {}
local SHEET = "xml_resources/rp_menu.xml"
local SLOT_WIDTH = UserInputService.TouchEnabled and 50 or 38
local TRACK_WIDTH = 8 * SLOT_WIDTH

function DiceSlider.mount(parent, resources, count, maximum, onChanged, zOffset)
    zOffset = zOffset or 0
    maximum = math.clamp(math.floor(maximum or 8), 1, 8)
    local left = (640 - TRACK_WIDTH) / 2
    local root =
        Widgets.frame(parent, "BattleDiceSlider", left, 29, TRACK_WIDTH, 43, nil, (250 + zOffset))
    local icons = {}
    local function create(name, x, y, sx, sy)
        local sprite = Hydra.Sprite.new(root, resources)
        if not sprite:setCell(resources:cell(SHEET, name)) then
            sprite:destroy()
            return nil
        end
        sprite:pose(x, y, sx or 1, sy or 1, 0, 1, (251 + zOffset))
        return sprite
    end
    local complete = true
    for index = 1, 8 do
        icons[index] =
            create("dice_sm_green00" .. index, (index - 1) * SLOT_WIDTH + (SLOT_WIDTH - 26) / 2, 0)
        if not icons[index] then
            complete = false
        end
    end
    local arrow = create("battle_slider_arrow", 0, 20)
    if not complete or not arrow then
        root:Destroy()
        return nil
    end
    create("battle_slider_left", 0, 19)
    for index = 1, 7 do
        create(
            "battle_slider_mid",
            23 + (index - 1) * (TRACK_WIDTH - 46) / 7,
            19,
            (TRACK_WIDTH - 46) / 7 / 23,
            1
        )
    end
    create("battle_slider_right", TRACK_WIDTH - 23, 19)
    local current = math.clamp(count, 1, maximum)
    local function redraw()
        for index, sprite in icons do
            local color = index <= current and Color3.new(1, 1, 1) or Color3.new(0.5, 0.5, 0.5)
            sprite:pose(
                (index - 1) * SLOT_WIDTH + 6,
                0,
                1,
                1,
                0,
                index <= maximum and 1 or 0,
                (252 + zOffset),
                color
            )
        end
        arrow:pose((current - 0.5) * SLOT_WIDTH - 16, 20, 1, 1, 0, 1, (253 + zOffset))
    end
    local input = Instance.new("TextButton")
    input.Name = "SliderTouch"
    input.Text = ""
    input.BackgroundTransparency = 1
    input.Size = UDim2.new(1, 0, 1, UserInputService.TouchEnabled and 9 or 0)
    input.ZIndex = (254 + zOffset)
    input.Parent = root

    local dragging
    local function selectPosition(position)
        local width = root.AbsoluteSize.X
        if width <= 0 then
            return
        end
        local nextCount = math.clamp(
            math.floor((position.X - root.AbsolutePosition.X) / width * 8) + 1,
            1,
            maximum
        )
        if nextCount ~= current then
            current = nextCount
            redraw()
            onChanged(current)
        end
    end

    input.InputBegan:Connect(function(event)
        if
            event.UserInputType == Enum.UserInputType.Touch
            or event.UserInputType == Enum.UserInputType.MouseButton1
        then
            dragging = event
            selectPosition(event.Position)
        end
    end)
    local moved = UserInputService.InputChanged:Connect(function(event)
        if
            dragging
            and (
                event == dragging
                or (
                    dragging.UserInputType == Enum.UserInputType.MouseButton1
                    and event.UserInputType == Enum.UserInputType.MouseMovement
                )
            )
        then
            selectPosition(event.Position)
        end
    end)
    local ended = UserInputService.InputEnded:Connect(function(event)
        if event == dragging then
            dragging = nil
        end
    end)
    root.Destroying:Connect(function()
        moved:Disconnect()
        ended:Disconnect()
    end)
    redraw()
    return root
end
return DiceSlider
