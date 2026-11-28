local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Hydra = require(ReplicatedStorage.Hydra)
local Menu = require(script.Parent.OriginalMenu)
local QuestView = {}

function QuestView.open(parent, resources, _kind, profile, catalogue, onClose)
    local quest = catalogue.static.quests[profile.data.quest_index + 1]
    local root = Instance.new("Frame")
    root.Name = "OriginalQuestXML"
    root.Size = UDim2.fromOffset(640, 400)
    root.BackgroundTransparency = 1
    root.Parent = parent
    local context, closed, busy = nil, false, false
    local function close()
        if closed then
            return
        end
        closed = true
        if context then
            context:destroy()
        end
        root:Destroy()
        onClose()
    end
    if not quest then
        task.defer(close)
        return { close = close }
    end
    local readyAt = os.clock() + 0.5
    local function read()
        if closed or busy or os.clock() < readyAt then
            return
        end
        busy = true
        local ok, message = profile:request("gs_quest_read", { quest_id = quest.id })
        if ok then
            close()
        else
            busy = false
            warn("Quest read failed:", message)
        end
    end
    local ok, result = xpcall(function()
        local definition = Menu.copy(
            assert(resources:menu("menus/quest_dialog.xml"), "Missing original quest_dialog.xml")
        )
        local template =
            assert(resources.data.templates.AnimatedContainer, "Missing AnimatedContainer template")
        Menu.requireImage(resources, "gfx/menu/popup_bg.png")
        Menu.requireImage(resources, "gfx/menu/menu_overlay.png")
        local top = Menu.child(definition, "QuestDialogRoot")
        local overlay = Menu.child(top, "bg")
        local shade = Menu.child(overlay, "Sprite")
        shade.props.spriteName = "gfx/menu/menu_overlay"
        shade.props.width, shade.props.height = 640, 400
        shade.props.visible = 0
        Menu.setSize(overlay, 640, 400)
        local popup = Menu.child(top, "PopupDialog")
        local background = Menu.child(popup, "bg")
        Menu.expand(background, template)
        local title = Menu.child(popup, "TitleText")
        local titleText = Menu.child(title, "Text")
        local desc = Menu.child(popup, "DescriptionText")
        local descText = Menu.child(desc, "Text")
        local tw = 640 * 0.55
        local th = 25
        local text = quest.description or ""
        -- Same fallback face and pixel size as MenuRedux. Add a line of
        -- clearance so the scaled Roblox label never drops the last line.
        local pixelSize = 16
        local dh = math.max(
            24,
            TextService:GetTextSize(
                text,
                pixelSize,
                Enum.Font.SourceSans,
                Vector2.new(tw - 8, 1000)
            ).Y
                + pixelSize
                + 4
        )
        local font = resources.data.fonts and resources.data.fonts.blue_highway
        if font and resources:image(font.image) ~= "" then
            local _, measured = Hydra.BitmapFont.measure(font, text, tw - 8, 1000, 1, true, false)
            dh = math.max(24, measured + 8)
        end
        Menu.setSize(title, tw, th)
        Menu.setSize(desc, tw, dh)
        titleText.props = {
            text = quest.name or "",
            font = "rp_font_title",
            size = 1,
            width = tw,
            height = th,
            alignment = 1,
            autoScale = 1,
        }
        descText.props = {
            text = text,
            font = "blue_highway",
            size = 1,
            pixelSize = pixelSize,
            width = tw,
            height = dh,
            alignment = 1,
            multiline = 1,
            clipText = 0,
        }
        local panel = Menu.child(background, "Sprite")
        local ph = math.max(48, th + dh + 12)
        Menu.setSize(background, 640 * 0.7, ph)
        panel.props = {
            spriteName = "gfx/menu/popup_bg",
            width = 640 * 0.7,
            height = ph,
            topHeight = 16,
            bottomHeight = 16,
            leftWidth = 16,
            rightWidth = 16,
        }
        for _, row in ipairs({
            { "ImageRight", quest.sheet_id, quest.image_id },
            { "ImageLeft", quest.sheet_id_left, quest.image_id_left },
            { "ImageBottom", quest.sheet_id_bottom, quest.image_id_bottom },
        }) do
            local node = Menu.child(popup, row[1])
            local sprite = Menu.child(node, "Sprite")
            local cell = row[2] and row[3] and resources:cell(row[2], row[3])
            if cell then
                local w, h = cell.ow or cell.w, cell.oh or cell.h
                -- Native quest art sits beside the dialog rather than covering the text.
                local scale = math.min(1, 92 / math.max(w, h))
                w, h = w * scale, h * scale
                Menu.setSize(node, w, h)
                sprite.props =
                    { sheetName = row[2], spriteName = row[3], width = w, height = h, visible = 1 }
                if row[1] == "ImageRight" then
                    local orientation = Menu.tag(node, "orientation")
                    orientation.attrs.hAnchor = "HCENTER"
                    orientation.attrs.xOffset =
                        tostring(math.min(24, (640 - 640 * 0.7) / 2 - w / 2 - 4))
                    orientation.attrs.yOffset = tostring(-h * 0.35)
                end
            else
                Menu.setSize(node, 0, 0)
                sprite.props.visible = 0
            end
        end
        local arrow = Menu.child(popup, "Anim")
        table.remove(popup.children, table.find(popup.children, arrow))
        local wrap = { tag = "element", attrs = { name = "Continue" }, children = {} }
        for i = #arrow.children, 1, -1 do
            local node = arrow.children[i]
            if node.tag == "position" or node.tag == "orientation" then
                table.insert(wrap.children, 1, node)
                table.remove(arrow.children, i)
            end
        end
        local group = assert(
            resources.data.animations["xml_bin/anim_continue_arrow.bin"],
            "Missing native continue animation"
        )
        local comp = assert(group.go, "Missing go composition")
        Menu.setSize(wrap, comp.width, comp.height)
        arrow.props = { animationName = "xml_bin/anim_continue_arrow.bin", animation = "go" }
        table.insert(wrap.children, arrow)
        table.insert(
            wrap.children,
            { tag = "touchComponent", attrs = { name = "Touch" }, children = {} }
        )
        table.insert(popup.children, wrap)
        return Hydra.MenuRedux.mount(root, resources, definition, {
            zOffset = 200,
            ["QuestDialogRoot/bg"] = read,
            ["QuestDialogRoot/PopupDialog/Continue"] = read,
        }, 640, 400)
    end, debug.traceback)
    if ok then
        context = result
        print("[Raft Pirates] Mounted original quest_dialog.xml")
    else
        warn("[Raft Pirates] Original quest_dialog.xml failed:\n" .. tostring(result))
        task.defer(close)
    end
    return { close = close }
end
return QuestView
