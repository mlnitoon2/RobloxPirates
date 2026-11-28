local Canvas = {}
Canvas.__index = Canvas

function Canvas.new(parent, width, height)
    local gui = Instance.new("ScreenGui")
    gui.Name = "HydraCanvas"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
    gui.Parent = parent
    local backdrop = Instance.new("Frame")
    backdrop.Name = "ViewportBackground"
    backdrop.BackgroundColor3 = Color3.fromRGB(8, 32, 53)
    backdrop.BorderSizePixel = 0
    backdrop.Size = UDim2.fromScale(1, 1)
    backdrop.ZIndex = 1
    backdrop.Parent = gui
    local root = Instance.new("Frame")
    root.Name = "Canvas"
    root.BackgroundColor3 = Color3.fromRGB(8, 32, 53)
    root.BorderSizePixel = 0
    root.AnchorPoint = Vector2.new(0.5, 0.5)
    root.Position = UDim2.fromScale(0.5, 0.5)
    root.Size = UDim2.fromOffset(width, height)
    root.ClipsDescendants = false
    root.Parent = gui
    local scale = Instance.new("UIScale")
    scale.Parent = root
    local dim = Instance.new("Frame")
    dim.Name = "ModalOverscan"
    dim.BackgroundTransparency = 1
    dim.Size = UDim2.fromScale(1, 1)
    dim.Visible = false
    dim.Parent = gui
    local strips = {}
    for i = 1, 4 do
        local strip = Instance.new("Frame")
        strip.BackgroundColor3 = Color3.new(0, 0, 0)
        strip.BackgroundTransparency = 0.48
        strip.BorderSizePixel = 0
        strip.ZIndex = 199
        strip.Parent = dim
        strips[i] = strip
    end
    local function resize()
        local s = gui.AbsoluteSize
        scale.Scale = math.max(0.01, math.min(s.X / width, s.Y / height))
        local rw, rh = width * scale.Scale, height * scale.Scale
        local x, y = math.max(0, (s.X - rw) / 2), math.max(0, (s.Y - rh) / 2)
        root:SetAttribute("ViewportWidth", s.X / scale.Scale)
        root:SetAttribute("ViewportHeight", s.Y / scale.Scale)
        strips[1].Size = UDim2.fromOffset(x, s.Y)
        strips[2].Position = UDim2.fromOffset(x + rw, 0)
        strips[2].Size = UDim2.fromOffset(x, s.Y)
        strips[3].Position = UDim2.fromOffset(x, 0)
        strips[3].Size = UDim2.fromOffset(rw, y)
        strips[4].Position = UDim2.fromOffset(x, y + rh)
        strips[4].Size = UDim2.fromOffset(rw, y)
    end
    local connection = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    return setmetatable({
        gui = gui,
        root = root,
        backdrop = backdrop,
        dim = dim,
        width = width,
        height = height,
        scale = scale,
        connection = connection,
    }, Canvas)
end

function Canvas:setModalDim(visible)
    self.dim.Visible = visible == true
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
