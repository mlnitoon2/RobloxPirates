local Canvas = {}
Canvas.__index = Canvas

function Canvas.new(parent, width, height)
    local gui = Instance.new("ScreenGui")
    gui.Name = "HydraCanvas"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
    gui.Parent = parent
    local root = Instance.new("Frame")
    root.Name = "Canvas"
    root.BackgroundColor3 = Color3.fromRGB(8, 32, 53)
    root.AnchorPoint = Vector2.new(0.5, 0.5)
    root.Position = UDim2.fromScale(0.5, 0.5)
    root.Size = UDim2.fromOffset(width, height)
    root.ClipsDescendants = true
    root.Parent = gui
    local scale = Instance.new("UIScale")
    scale.Parent = root
    local function resize()
        local s = gui.AbsoluteSize
        scale.Scale = math.max(0.01, math.min(s.X / width, s.Y / height))
    end
    local connection = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    return setmetatable({
        gui = gui,
        root = root,
        width = width,
        height = height,
        scale = scale,
        connection = connection,
    }, Canvas)
end

function Canvas:point(screen)
    return (Vector2.new(screen.X, screen.Y) - self.root.AbsolutePosition) / self.scale.Scale
end

function Canvas:createClip(parent, x, y, width, height)
    local viewport = Instance.new("Frame")
    viewport.Name = "HydraClip"
    viewport.BackgroundTransparency = 1
    viewport.BorderSizePixel = 0
    viewport.ClipsDescendants = true
    viewport.Position = UDim2.fromOffset(x, y)
    viewport.Size = UDim2.fromOffset(math.max(0, width), math.max(0, height))
    viewport.Parent = parent or self.root
    return viewport
end

function Canvas:destroy()
    self.connection:Disconnect()
    self.gui:Destroy()
end
return Canvas
