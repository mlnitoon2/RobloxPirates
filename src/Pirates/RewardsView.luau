local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Widgets = require(script.Parent.Widgets)
local RewardsView = {}

function RewardsView.open(parent, resources, catalogue, grants, onClose, heading, beforeClose)
    local root = Widgets.frame(parent, "DiveRewards", 0, 0, 640, 400, Color3.new(0, 0, 0), 550)
    root.BackgroundTransparency = 0.45
    root.Active = true
    local count = 0
    for _, amount in grants do
        if amount > 0 then
            count += 1
        end
    end
    local height = math.max(216, 100 + math.ceil(count / 4) * 56)
    local panel = Widgets.frame(
        root,
        "Panel",
        105,
        (400 - height) / 2,
        430,
        height,
        Color3.fromRGB(10, 30, 36),
        551
    )
    local cell = resources:raw("gfx/menu/popup_bg.png")
    if cell and resources:image(cell.image) ~= "" then
        Hydra.NineSlice.new(
            panel,
            resources,
            cell,
            { left = 16, right = 16, top = 16, bottom = 16 },
            430,
            height,
            552
        )
    end
    local title =
        Widgets.text(panel, "Heading", heading or "Salvage collected!", 0, 10, 430, 30, 555)
    title.TextSize = 23
    local ids = {}
    for id, amount in grants do
        if amount > 0 then
            table.insert(ids, tonumber(id))
        end
    end
    table.sort(ids)
    if #ids == 0 then
        Widgets.text(panel, "Empty", "No salvage collected.", 0, 76, 430, 40, 557)
    end
    for i, id in ids do
        local m = catalogue.materials[id]
        local count = math.min(4, #ids - math.floor((i - 1) / 4) * 4)
        local x = (430 - count * 98) / 2 + ((i - 1) % 4) * 98
        local y = 47 + math.floor((i - 1) / 4) * 56
        local icon = m
            and resources:cell(
                "xml_resources/" .. m.sheet_id:gsub("^xml_resources/", ""),
                m.image_id
            )
        if icon then
            local sprite = Hydra.Sprite.new(panel, resources)
            if sprite:setCell(icon) then
                local scale = math.min(32 / (icon.ow or icon.w), 32 / (icon.oh or icon.h))
                sprite:pose(x + 49 - (icon.ow or icon.w) * scale / 2, y, scale, scale, 0, 1, 556)
            end
        end
        local label = Widgets.text(
            panel,
            "Reward" .. i,
            "+" .. grants[tostring(id)] .. " " .. (m and m.name or tostring(id)),
            x,
            y + 34,
            98,
            20,
            557
        )
        label.TextSize = 14
    end
    local closed = false
    local busy = false
    local function close()
        if closed or busy then
            return
        end
        if beforeClose then
            busy = true
            local ok = beforeClose()
            busy = false
            if not ok then
                title.Text = "Unable to collect; try again"
                return
            end
        end
        closed = true
        root:Destroy()
        onClose()
    end
    local ok = Widgets.button(panel, "OK", "OK", 145, height - 45, 140, 40, close)
    ok.ZIndex = 558
    return { close = close }
end
return RewardsView
