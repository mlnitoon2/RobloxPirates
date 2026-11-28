local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Hydra = require(ReplicatedStorage.Hydra)
local QuestView = {}

local function child(node, name)
    for _, entry in node.children or {} do
        if entry.attrs and entry.attrs.name == name then
            return entry
        end
    end
end

local function copy(node)
    local result = table.clone(node)
    result.attrs = table.clone(node.attrs or {})
    result.props = table.clone(node.props or {})
    result.children = {}
    for _, entry in node.children or {} do
        -- Native C++ messages and animation lifecycle are bridged below.
        if entry.tag ~= "event" and entry.tag ~= "function" then
            table.insert(result.children, copy(entry))
        end
    end
    return result
end

function QuestView.open(parent, resources, _kind, profile, catalogue, onClose)
    local quest = catalogue.static.quests[profile.data.quest_index + 1]
    local original = resources:menu("menus/quest_dialog.xml")
    local template = (resources.data.templates or {}).AnimatedContainer
    if not quest then
        task.defer(onClose)
        return { close = function() end }
    end
    if not original or not template then
        warn(
            "Raft Pirates: install the original quest_dialog.xml and AnimatedContainer resource pack"
        )
        task.defer(onClose)
        return { close = function() end }
    end

    local definition = copy(original)
    local root = assert(child(definition, "QuestDialogRoot"))
    local popup = assert(child(root, "PopupDialog"))
    local background = assert(child(popup, "bg"))
    local title = assert(child(child(popup, "TitleText"), "Text"))
    local description = assert(child(child(popup, "DescriptionText"), "Text"))
    -- Original XML specifies 55% screen width, automatic render height,
    -- and a popup width of 70%. Compute text heights before layout.
    local textWidth = 640 * 0.55
    local titleHeight = 25
    local descriptionHeight = math.max(
        20,
        TextService:GetTextSize(
            quest.description or "",
            20,
            Enum.Font.SourceSans,
            Vector2.new(textWidth, 400)
        ).Y
    )
    title.props.text = quest.name or ""
    title.props.width = textWidth
    title.props.height = titleHeight
    title.props.font = "rp_font_title"
    title.props.alignment = 1
    title.props.autoScale = 1
    description.props.text = quest.description or ""
    description.props.width = textWidth
    description.props.height = descriptionHeight
    description.props.font = "blue_highway"
    description.props.alignment = 1
    description.props.multiline = 1
    -- Expand the actual AnimatedContainer template; its C++-driven
    -- open/close animation is not yet available through this bridge.
    background.tag = "element"
    for _, entry in template.children or {} do
        if entry.tag == "size" or entry.tag == "ninesliceComponent" then
            table.insert(background.children, copy(entry))
        end
    end
    local panel = assert(child(background, "Sprite"))
    panel.props.spriteName = "gfx/menu/popup_bg"
    panel.props.width = 640 * 0.7
    panel.props.height = titleHeight + descriptionHeight - 5
    panel.props.topHeight, panel.props.bottomHeight = 16, 16
    panel.props.leftWidth, panel.props.rightWidth = 16, 16
    local shade = assert(child(child(root, "bg"), "Sprite"))
    shade.props.spriteName = "gfx/menu/menu_overlay"
    shade.props.width, shade.props.height = 640, 400
    for _, entry in ipairs({
        { "ImageRight", quest.sheet_id, quest.image_id },
        { "ImageLeft", quest.sheet_id_left, quest.image_id_left },
        { "ImageBottom", quest.sheet_id_bottom, quest.image_id_bottom },
    }) do
        local item = child(popup, entry[1])
        local sprite = child(item, "Sprite")
        if entry[2] and entry[3] and entry[3] ~= "" then
            sprite.props.sheetName, sprite.props.spriteName = entry[2], entry[3]
        else
            sprite.props.visible = 0
        end
    end
    local arrow = child(popup, "Anim")
    -- AE component layout is not solved independently of its parent by
    -- MenuRedux yet. Preserve its original relative anchors in an element.
    if arrow then
        local index = table.find(popup.children, arrow)
        table.remove(popup.children, index)
        local wrapper = { tag = "element", attrs = { name = "Continue" }, children = {} }
        for i = #arrow.children, 1, -1 do
            local node = arrow.children[i]
            if node.tag == "position" or node.tag == "orientation" then
                table.insert(wrapper.children, 1, node)
                table.remove(arrow.children, i)
            end
        end
        arrow.props.animationName = "xml_bin/anim_continue_arrow.bin"
        arrow.props.animation = "go"
        table.insert(wrapper.children, arrow)
        table.insert(wrapper.children, { tag = "touchComponent", attrs = { name = "Touch" } })
        table.insert(popup.children, wrapper)
    end
    local frame = Instance.new("Frame")
    frame.Name = "OriginalQuestDialog"
    frame.Size = UDim2.fromOffset(640, 400)
    frame.BackgroundTransparency = 1
    frame.Parent = parent
    frame.ZIndex = 200
    local context
    local closed, busy = false, false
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
    local function read()
        if closed or busy then
            return
        end
        busy = true
        local ok, message = profile:request("gs_quest_read", { quest_id = quest.id })
        if ok then
            close()
        else
            busy = false
            warn("Raft Pirates quest:", message)
        end
    end
    local ok, result = pcall(Hydra.MenuRedux.mount, frame, resources, definition, {
        zOffset = 200,
        ["QuestDialogRoot/bg"] = read,
        ["QuestDialogRoot/PopupDialog/Continue"] = read,
    }, 640, 400)
    if not ok then
        warn("Raft Pirates native quest menu:", result)
        task.defer(close)
    else
        context = result
    end
    return { close = close }
end
return QuestView
