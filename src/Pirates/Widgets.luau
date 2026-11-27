local Widgets = {}

function Widgets.frame(parent, name, x, y, w, h, color, z)
    local g = Instance.new("Frame")
    g.Name = name
    g.Position = UDim2.fromOffset(x, y)
    g.Size = UDim2.fromOffset(w, h)
    g.BackgroundColor3 = color or Color3.new(0, 0, 0)
    g.BackgroundTransparency = color and 0 or 1
    g.BorderSizePixel = 0
    g.ZIndex = z or 1
    g.Parent = parent
    return g
end

function Widgets.text(parent, name, text, x, y, w, h, z)
    local g = Instance.new("TextLabel")
    g.Name = name
    g.Text = text
    g.Position = UDim2.fromOffset(x, y)
    g.Size = UDim2.fromOffset(w, h)
    g.BackgroundTransparency = 1
    g.Font = Enum.Font.GothamBold
    g.TextColor3 = Color3.fromRGB(255, 242, 193)
    g.TextSize = 15
    g.ZIndex = z or 10
    g.Parent = parent
    return g
end

function Widgets.button(parent, name, text, x, y, w, h, fn)
    local g = Instance.new("TextButton")
    g.Name = name
    g.Text = text
    g.Position = UDim2.fromOffset(x, y)
    g.Size = UDim2.fromOffset(w, h)
    g.BackgroundColor3 = Color3.fromRGB(43, 65, 82)
    g.TextColor3 = Color3.fromRGB(255, 242, 193)
    g.Font = Enum.Font.GothamBold
    g.TextSize = 14
    g.BorderSizePixel = 0
    g.ZIndex = 250
    g.Parent = parent
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 5)
    corner.Parent = g
    g.Activated:Connect(fn)
    return g
end
return Widgets
