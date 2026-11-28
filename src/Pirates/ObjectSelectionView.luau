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
    local finish = component and component.finish_at or raft.finish_at or 0
    local frame = Widgets.frame(parent, "ObjectSelection", 0, 0, 640, 400, nil, 280)
    local panel =
        Widgets.frame(frame, "ObjectPanel", 35, 302, 570, 90, Color3.fromRGB(41, 62, 72), 280)
    local cell = resources:raw("gfx/menu/popup_bg.png")
    if cell and cell.w > 0 and resources:image(cell.image) ~= "" then
        panel.BackgroundTransparency = 1
        Hydra.NineSlice.new(
            panel,
            resources,
            cell,
            { left = 16, right = 16, top = 16, bottom = 16 },
            570,
            90,
            280
        )
    end
    local title =
        Widgets.text(panel, "Name", definition and definition.name or "Raft", 0, 0, 570, 24, 290)
    title.TextSize = 15
    if state == 2 then
        title.TextColor3 = Color3.fromRGB(255, 90, 65)
        title.Text ..= " (Destroyed)"
    elseif points < maximum then
        title.TextColor3 = Color3.fromRGB(255, 176, 64)
        title.Text ..= " (Damaged)"
    end
    Widgets.text(panel, "BP", string.format("BP: %d / %d", points, maximum), 0, 22, 570, 17, 290)

    local context
    local closed = false
    local function close()
        if closed then
            return
        end
        closed = true
        if context then
            context:destroy()
        end
        frame:Destroy()
        onClose()
    end

    local entries = {}
    if state == 1 then
        table.insert(entries, { name = "Complete", command = "gs_build_complete" })
        if finish > os.time() then
            table.insert(entries, { name = "Use Fast Clock", command = "gs_use_clock" })
        end
    else
        if points < maximum or state == 2 then
            table.insert(entries, { name = "Repair", command = "gs_build_repair" })
        end
        if component and state == 0 and raft.state == 0 then
            table.insert(entries, { name = "Move", command = "move" })
            table.insert(entries, { name = "Flip", command = "flip" })
        end
        if not component then
            for _, part in raft.components do
                if part.state ~= 1 and (part.state == 2 or part.bp < part.definition.bp) then
                    table.insert(entries, { name = "Repair All", command = "repair_all" })
                    break
                end
            end
        end
        if component or (raft.id ~= 1 and raft.id ~= 2) then
            table.insert(
                entries,
                state == 2 and { name = "Salvage", command = "gs_salvage" }
                    or { name = "Remove", command = "gs_build_remove" }
            )
        end
    end
    local confirming = false
    local function perform(entry)
        if closed then
            return
        end
        if
            (entry.command == "gs_build_remove" or entry.command == "gs_salvage") and not confirming
        then
            confirming = true
            return false
        end
        close()
        onAction(entry.command, raft.id, componentId, component)
        return true
    end

    local icons = {
        move = "btn_move",
        gs_build_remove = "btn_dismantle",
        gs_salvage = "rp_challenge_salvage",
        gs_build_repair = "btn_repair",
        repair_all = "btn_repair",
        gs_use_clock = "btn_clock",
        gs_build_complete = "btn_yes",
        flip = "btn_green",
    }
    table.insert(entries, { name = "Back", command = "close" })
    local slot = math.min(78, 550 / #entries)
    local left = (570 - slot * #entries) / 2
    for index, entry in entries do
        local x = left + (index - 1) * slot
        local button = Widgets.button(panel, entry.name, "", x + 2, 39, slot - 4, 33, function()
            if entry.command == "close" then
                close()
                return
            end
            if perform(entry) == false then
                title.Text = "Tap again to confirm " .. string.lower(entry.name)
            end
        end)
        button.ZIndex = 300
        local cell =
            resources:cell("xml_resources/rp_menu.xml", icons[entry.command] or "btn_return")
        if cell and resources:image(cell.image) ~= "" then
            button.BackgroundTransparency = 1
            local art = Hydra.Sprite.new(panel, resources)
            art:setCell(cell)
            local size = math.min(32 / (cell.ow or cell.w), 32 / (cell.oh or cell.h))
            art:pose(x + (slot - (cell.ow or cell.w) * size) / 2, 39, size, size, 0, 1, 299)
        else
            button.Text = entry.name
        end
        local label = Widgets.text(panel, "ActionLabel", entry.name, x, 72, slot, 16, 301)
        label.TextSize = 10
    end
    return { close = close }
end

return ObjectSelectionView
