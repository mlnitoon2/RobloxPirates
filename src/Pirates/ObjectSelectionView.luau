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

    local templates = resources.data.templates or {}
    local originalActions = {
        ["gs_build_remove"] = "destroy",
        ["gs_salvage"] = "salvage",
        ["gs_build_repair"] = "repair",
        ["move"] = "move",
        ["gs_use_clock"] = "fast_clock",
        ["gs_build_complete"] = "build",
    }
    -- Only mount the original template when every selected action has a native
    -- equivalent. Flip still uses the existing fallback until its UI is recovered.
    local nativeEntries = {}
    for _, entry in entries do
        if originalActions[entry.command] then
            table.insert(nativeEntries, entry)
        end
    end
    if
        #nativeEntries > 0
        and templates.ObjectSelectPopup
        and templates.ObjectActionButton
        and resources:image("gfx/menu/rp_menu.png") ~= ""
    then
        local bus = Hydra.MessageBus.new()
        local bindings = {
            zOffset = 280,
            bus = bus,
            environment = {
                game = {
                    engineReceiver = function()
                        return bus
                    end,
                    MsgSpecificMaterialAvailAmountRequest = function()
                        return { name = "rp::MsgSpecificMaterialAvailAmountRequest" }
                    end,
                },
            },
        }
        for index, entry in nativeEntries do
            bindings["Selection/Button" .. index .. "/Button"] = function()
                if perform(entry) == false then
                    title.Text = "Tap remove again to confirm"
                end
            end
        end
        local definition = {
            children = {
                {
                    tag = "template",
                    attrs = { type = "ObjectSelectPopup", name = "Selection" },
                    children = {},
                },
            },
        }
        local ok, mounted =
            pcall(Hydra.MenuRedux.mount, frame, resources, definition, bindings, 640, 400)
        if ok then
            context = mounted
            local usable = true
            for index = 1, 6 do
                local path = "Selection/Button" .. index
                local button = context:GetElement(path)
                local touch = context:GetComponent(path .. "/Button", "Touch")
                local sprite = context:GetComponent(path .. "/Button", "UpSprite")
                if not button or not touch or not sprite then
                    usable = false
                    break
                end
                if nativeEntries[index] then
                    button("action"):SetString(originalActions[nativeEntries[index].command])
                    context:dispatch(path, "enableMe")
                    touch("enabled"):SetInt(1)
                    if sprite("width"):GetInt() <= 0 then
                        usable = false
                        break
                    end
                else
                    context:dispatch(path, "disableMe")
                    touch("enabled"):SetInt(0)
                end
            end
            if usable then
                context:dispatch("Selection/Bg", "enableMe")
                context:dispatch("Selection/Gears", "disableMe")
                context:solve()
                -- Keep the actual BP visible in a compact caption outside the
                -- native action bar and retain a separate flip control.
                panel.Visible = false
                local caption = Widgets.text(
                    frame,
                    "SelectedObject",
                    string.format(
                        "%s • %d/%d BP",
                        definition and definition.name or "Raft",
                        points,
                        maximum
                    ),
                    80,
                    205,
                    480,
                    35,
                    590
                )
                title = caption
                for _, entry in entries do
                    if entry.command == "flip" or entry.command == "repair_all" then
                        local flip = Widgets.button(
                            frame,
                            entry.name,
                            entry.name,
                            10,
                            348,
                            120,
                            42,
                            function()
                                perform(entry)
                            end
                        )
                        flip.ZIndex = 590
                    end
                end
                local dismiss = Widgets.button(frame, "Close", "Back", 530, 348, 100, 42, close)
                dismiss.ZIndex = 590
                return { close = close }
            end
            context:destroy()
            context = nil
        end
    end

    for index, entry in entries do
        local x = 8 + (index - 1) % 3 * 118
        local y = 61 + math.floor((index - 1) / 3) * 39
        local button
        button = Widgets.button(panel, entry.name, entry.name, x, y, 114, 34, function()
            if closed then
                return
            end
            if
                (entry.command == "gs_build_remove" or entry.command == "gs_salvage")
                and not confirming
            then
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
