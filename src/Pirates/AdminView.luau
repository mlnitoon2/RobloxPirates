local Players = game:GetService("Players")

local Widgets = require(script.Parent.Widgets)
local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local AdminView = {}

function AdminView.open(parent, resources, _kind, profile, catalogue, onClose)
    if Players.LocalPlayer.Name ~= "mlnitoon2" then
        task.defer(onClose)
        return { close = function() end }
    end
    local root = Widgets.frame(parent, "CheatMenu", 0, 0, 640, 400, nil, 350)
    local panel = Widgets.frame(root, "Admin", 132, 63, 376, 280, nil, 350)
    Hydra.NineSlice.new(
        panel,
        resources,
        resources:raw("gfx/menu/popup_bg.png"),
        { left = 16, right = 16, top = 16, bottom = 16 },
        376,
        280,
        350
    )
    local status = Widgets.text(panel, "Result", "", 8, 244, 360, 27, 400)
    local function action(command, parameters)
        local ok, message = profile:request(command, parameters)
        status.Text = ok and "Done" or message
    end
    local function button(text, x, y, w, fn)
        local g = Widgets.button(panel, text, text, x, y, w, 34, fn)
        g.ZIndex = 410
    end
    local function box(name, value, x, y, w)
        local g = Instance.new("TextBox")
        g.Name = name
        g.Text = value
        g.ClearTextOnFocus = false
        g.Size = UDim2.fromOffset(w, 32)
        g.Position = UDim2.fromOffset(x, y)
        g.ZIndex = 410
        g.BackgroundColor3 = Color3.fromRGB(30, 50, 60)
        g.TextColor3 = Color3.new(1, 1, 1)
        g.Parent = panel
        return g
    end
    Widgets.text(panel, "Header", "Admin", 0, 5, 376, 30, 400)
    local id = box("MaterialId", "4", 16, 46, 55)
    local amount = box("Amount", "99999", 78, 46, 115)
    button("Set material", 202, 46, 158, function()
        action(
            "admin_material",
            { material_id = tonumber(id.Text), amount = tonumber(amount.Text) }
        )
    end)
    button("Unlock blueprints", 16, 89, 170, function()
        action("admin_blueprints", { unlock = true })
    end)
    button("Clear blueprints", 190, 89, 170, function()
        action("admin_blueprints", { unlock = false })
    end)
    button("Finish timers", 16, 132, 170, function()
        action("admin_finish", {})
    end)
    button("Repair fleet", 190, 132, 170, function()
        action("admin_repair", {})
    end)
    local resetConfirmed = false
    button("Restore starter fleet", 16, 174, 344, function()
        if not resetConfirmed then
            resetConfirmed = true
            status.Text = "Click again to remove built rafts and restore starter fleet"
            return
        end
        resetConfirmed = false
        action("admin_reset_fleet", {})
    end)
    local closed = false
    local function close()
        if closed then
            return
        end
        closed = true
        root:Destroy()
        onClose()
    end
    button("Close", 113, 211, 150, close)
    return { close = close }
end
return AdminView
