local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)
local Widgets = require(script.Parent.Widgets)

local ObjectSelectionView = {}

function ObjectSelectionView.open(parent, resources, raft, componentId, onAction, onClose)
    local component = componentId ~= 0 and raft.components[componentId] or nil
    if componentId ~= 0 and not component then
        return nil
    end

    local definition = component and component.definition or raft.definition
    local points = component and component.bp or raft.bp
    local maximum = definition and definition.bp or points
    local state = component and component.state or raft.state
    local finish = component and component.finish_at or 0
    local frame = Widgets.frame(parent, "ObjectSelection", 0, 0, 640, 400, nil, 280)
    local panel =
        Widgets.frame(frame, "ObjectPanel", 135, 247, 370, 145, Color3.fromRGB(41, 62, 72), 280)
    local cell = resources:raw("gfx/menu/popup_bg.png")
    if cell and cell.w > 0 and resources:image(cell.image) ~= "" then
        panel.BackgroundTransparency = 1
        Hydra.NineSlice.new(
            panel,
            resources,
            cell,
            { left = 16, right = 16, top = 16, bottom = 16 },
            370,
            145,
            280
        )
    end
    local title =
        Widgets.text(panel, "Name", definition and definition.name or "Raft", 0, 3, 370, 28, 290)
    title.TextSize = 18
    Widgets.text(panel, "BP", string.format("BP: %d / %d", points, maximum), 0, 32, 370, 24, 290)

    local closed = false
    local function close()
        if closed then
            return
        end
        closed = true
        frame:Destroy()
        onClose()
    end

    local entries = {}
    if state == 1 then
        table.insert(entries, { name = "Complete", command = "gs_build_complete" })
        if finish > os.time() then
            table.insert(entries, { name = "Use Time Piece", command = "gs_use_clock" })
        end
    else
        if points < maximum or state == 2 then
            table.insert(entries, { name = "Repair", command = "gs_build_repair" })
        end
        if component and state == 0 and raft.state == 0 then
            table.insert(entries, { name = "Move", command = "move" })
            table.insert(entries, { name = "Flip", command = "flip" })
        end
        table.insert(entries, { name = "Remove", command = "gs_build_remove" })
    end
    local confirming = false
    for index, entry in entries do
        local x = 8 + (index - 1) % 3 * 118
        local y = 61 + math.floor((index - 1) / 3) * 39
        local button
        button = Widgets.button(panel, entry.name, entry.name, x, y, 114, 34, function()
            if closed then
                return
            end
            if entry.command == "gs_build_remove" and not confirming then
                confirming = true
                button.Text = "Confirm remove"
                return
            end
            close()
            onAction(entry.command, raft.id, componentId, component)
        end)
        button.ZIndex = 295
    end
    local dismiss = Widgets.button(frame, "Close", "Back", 510, 348, 120, 42, close)
    dismiss.ZIndex = 295
    return { close = close }
end

return ObjectSelectionView
