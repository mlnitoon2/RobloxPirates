local UserInputService = game:GetService("UserInputService")
local Canvas = {}
Canvas.__index = Canvas

function Canvas.new(parent, width, height)
    local gui = Instance.new("ScreenGui")
    gui.Name = "HydraCanvas"
    gui.IgnoreGuiInset = true
    gui.ScreenInsets = Enum.ScreenInsets.None
    gui.ClipToDeviceSafeArea = false
    if UserInputService.TouchEnabled then
        gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
        gui.ClipToDeviceSafeArea = true
    end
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
    root.BackgroundTransparency = 1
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
    dim.BackgroundColor3 = Color3.new(0, 0, 0)
    dim.BackgroundTransparency = 0.48
    dim.BorderSizePixel = 0
    dim.Size = UDim2.fromScale(1, 1)
    dim.ZIndex = 199
    dim.Visible = false
    dim.Parent = gui
    local function resize()
        local s = gui.AbsoluteSize
        scale.Scale = math.max(0.01, math.min(s.X / width, s.Y / height))
        root:SetAttribute("ViewportWidth", s.X / scale.Scale)
        root:SetAttribute("ViewportHeight", s.Y / scale.Scale)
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

-- Modal submenus must shade the real viewport, not the 640x400 game canvas.
-- Keep the shade outside UIScale and destroy it with its owning dialog.

function Canvas.modalShade(owner, priority, transparency)
    local gui = owner:FindFirstAncestorOfClass("ScreenGui")
    assert(gui, "Modal shade requires a ScreenGui")
    local shade = Instance.new("Frame")
    shade.Name = "ViewportModalShade"
    shade.BackgroundColor3 = Color3.new(0, 0, 0)
    shade.BackgroundTransparency = transparency or 0.48
    shade.BorderSizePixel = 0
    shade.Size = UDim2.fromScale(1, 1)
    shade.ZIndex = priority or 199
    shade.Active = true
    shade.Parent = gui
    local connection = owner.Destroying:Connect(function()
        shade:Destroy()
    end)
    shade.Destroying:Connect(function()
        connection:Disconnect()
    end)
    return shade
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
