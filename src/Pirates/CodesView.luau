local Widgets = require(script.Parent.Widgets)
local RewardsView = require(script.Parent.RewardsView)
local CodesView = {}

function CodesView.open(parent, resources, profile, catalogue, onClose)
    local root = Widgets.frame(parent, "Codes", 0, 0, 640, 400, Color3.new(0, 0, 0), 500)
    root.BackgroundTransparency = 0.45
    root.Active = true
    local panel = Widgets.frame(root, "Panel", 110, 94, 420, 212, Color3.fromRGB(10, 30, 36), 501)
    local title = Widgets.text(panel, "Title", "Redeem a code", 0, 12, 420, 35, 502)
    title.TextSize = 24
    local input = Instance.new("TextBox")
    input.Name = "Code"
    input.PlaceholderText = "Enter code"
    input.Text = ""
    input.ClearTextOnFocus = false
    input.TextSize = 20
    input.Font = Enum.Font.Gotham
    input.TextColor3 = Color3.new(1, 1, 1)
    input.BackgroundColor3 = Color3.fromRGB(34, 59, 64)
    input.Position = UDim2.fromOffset(32, 62)
    input.Size = UDim2.fromOffset(356, 44)
    input.ZIndex = 503
    input.Parent = panel
    local status = Widgets.text(panel, "Status", "", 12, 110, 396, 30, 503)
    local closed, busy = false, false
    local reward
    local function close()
        if closed then
            return
        end
        closed = true
        if reward then
            reward.close()
        end
        root:Destroy()
        onClose()
    end
    local function redeem()
        if closed or busy then
            return
        end
        busy = true
        local ok, msg, result = profile:request("redeem_code", { code = input.Text })
        busy = false
        if closed then
            return
        end
        if ok and result and result.materials then
            panel.Visible = false
            reward = RewardsView.open(root, resources, catalogue, result.materials, function()
                reward = nil
                close()
            end, "Code redeemed!")
        else
            status.Text = msg or "Unable to redeem code"
        end
    end
    local go = Widgets.button(panel, "Redeem", "Redeem", 32, 151, 224, 44, redeem)
    go.ZIndex = 504
    go.BackgroundColor3 = Color3.fromRGB(67, 133, 44)
    local back = Widgets.button(panel, "Back", "Back", 266, 151, 122, 44, close)
    back.ZIndex = 504
    input.FocusLost:Connect(function(enter)
        if enter then
            redeem()
        end
    end)
    return { close = close }
end
return CodesView
