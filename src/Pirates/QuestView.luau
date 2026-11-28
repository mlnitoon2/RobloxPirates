local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Hydra = require(ReplicatedStorage.Hydra)
local Menu = require(script.Parent.OriginalMenu)
local QuestView = {}
local Widgets = require(script.Parent.Widgets)
local TweenService = game:GetService("TweenService")

-- Adapt the original quest_log.xml / QuestButton slide-in list to the
-- existing player profile's concurrent non-tutorial objectives.

local function openLog(parent, resources, profile, catalogue, onClose)
    local root = Widgets.frame(parent, "QuestLog", 0, 0, 640, 400, nil, 300)
    local panel =
        Widgets.frame(root, "DialogPopup", -272, 0, 272, 400, Color3.fromRGB(11, 30, 32), 310)
    local art = resources:raw("gfx/menu/menu_popup_half.png")
    if art and resources:image(art.image) ~= "" then
        local sprite = Hydra.Sprite.new(panel, resources)
        sprite:setCell(art)
        sprite:pose(272, 0, -272 / (art.ow or art.w), 400 / (art.oh or art.h), 0, 1, 311)
    end
    TweenService:Create(panel, TweenInfo.new(0.2), { Position = UDim2.fromOffset(0, 0) }):Play()
    local list = Instance.new("ScrollingFrame")
    list.Name = "QuestEntries"
    list.Size = UDim2.fromOffset(260, 328)
    list.Position = UDim2.fromOffset(6, 44)
    list.BackgroundTransparency = 1
    list.ScrollBarThickness = 3
    list.ZIndex = 315
    list.Parent = panel
    local closed = false
    local function close()
        if closed then
            return
        end
        closed = true
        root:Destroy()
        onClose()
    end
    local function label(parent, name, value, x, y, w, h, size)
        local font = resources.data.fonts.blue_highway
        if font and resources:image(font.image) ~= "" then
            local b = Hydra.BitmapFont.new(parent, resources, font)
            b.root.Name = name
            b.root.Position = UDim2.fromOffset(x, y)
            b.root.Size = UDim2.fromOffset(w, h)
            b:draw(value, w, h, size or 1, true, true, "LEFT", Color3.new(1, 1, 1), 330, 1, true)
        else
            local g = Widgets.text(parent, name, value, x, y, w, h, 330)
            g.TextWrapped = true
            g.Font = Enum.Font.SourceSans
            g.TextSize = 12
            g.TextXAlignment = Enum.TextXAlignment.Left
        end
    end
    label(panel, "Title", "Quest Log", 12, 6, 220, 32, 1.1)
    local exit = Widgets.button(panel, "Close", "X", 230, 6, 34, 32, close)
    exit.ZIndex = 340
    local claimedNow = {}
    local function render()
        if closed then
            return
        end
        local position = list.CanvasPosition
        list:ClearAllChildren()
        local data = profile.data
        local active = {}
        if data.quest_index < 10 then
            local q = catalogue.static.quests[data.quest_index + 1]
            if q then
                table.insert(active, q)
            end
        else
            for _, q in catalogue.static.quests do
                if
                    q.quest_type_id ~= 1
                    and q.visible
                    and not (data.quest_completed or {})[tostring(q.id)]
                    and not claimedNow[q.id]
                then
                    table.insert(active, q)
                end
            end
        end
        table.sort(active, function(a, b)
            local ap = (data.quest_progress or {})[tostring(a.id)] or 0
            local bp = (data.quest_progress or {})[tostring(b.id)] or 0
            local ar = ap >= (a.target or 1)
            local br = bp >= (b.target or 1)
            if ar ~= br then
                return ar
            end
            return a.id < b.id
        end)
        for i, q in active do
            local card = Widgets.frame(
                list,
                "Quest" .. q.id,
                0,
                (i - 1) * 94,
                252,
                90,
                Color3.fromRGB(22, 48, 49),
                320
            )
            local backing = resources:raw("gfx/menu/scale_box.png")
            if backing and resources:image(backing.image) ~= "" then
                Hydra.NineSlice.new(
                    card,
                    resources,
                    backing,
                    { left = 6, right = 6, top = 6, bottom = 6 },
                    252,
                    90,
                    321
                )
            end
            label(card, "Name", q.name, 7, 3, 238, 22, 0.9)
            label(card, "Description", q.description, 7, 24, 238, 35, 0.75)
            local n = (data.quest_progress or {})[tostring(q.id)] or 0
            label(
                card,
                "Progress",
                tostring(n) .. "/" .. tostring(q.target or 1),
                7,
                64,
                65,
                20,
                0.8
            )
            local rewards = {}
            for id, amount in q.rewards or {} do
                local material = catalogue.materials[tonumber(id)]
                table.insert(
                    rewards,
                    "+" .. amount .. " " .. (material and material.name or "material")
                )
            end
            label(
                card,
                "Reward",
                table.concat(rewards, ", "),
                75,
                64,
                (q.quest_type_id ~= 1 and n >= (q.target or 1)) and 98 or 170,
                20,
                0.7
            )
            if q.quest_type_id ~= 1 and q.quest_type_id ~= nil and n >= (q.target or 1) then
                local claim = Widgets.button(card, "Claim", "Claim", 176, 58, 72, 30, function()
                    local ok, message = profile:request("gs_quest_claim", { quest_id = q.id })
                    if ok then
                        claimedNow[q.id] = true
                        render()
                    else
                        warn("Quest claim:", message)
                    end
                end)
                claim.BackgroundColor3 = Color3.fromRGB(67, 133, 44)
                claim.ZIndex = 340
            elseif q.quest_type_id == 1 and q.event == "read" then
                local read = Widgets.button(card, "Read", "Read", 180, 58, 68, 28, function()
                    local ok = profile:request("gs_quest_read", { quest_id = q.id })
                    if ok then
                        close()
                    end
                end)
                read.ZIndex = 340
            end
        end
        if #active == 0 then
            label(list, "Done", "All quests completed!", 8, 10, 242, 48, 1)
        end
        list.CanvasSize = UDim2.fromOffset(0, #active * 94)
        list.CanvasPosition = Vector2.new(0, math.min(position.Y, math.max(0, #active * 94 - 328)))
    end
    render()
    return { close = close }
end

function QuestView.open(parent, resources, kind, profile, catalogue, onClose)
    if kind ~= "QuestPopup" then
        return openLog(parent, resources, profile, catalogue, onClose)
    end
    local quest = catalogue.static.quests[profile.data.quest_index + 1]
    local root = Instance.new("Frame")
    root.Name = "OriginalQuestXML"
    root.Size = UDim2.fromOffset(640, 400)
    root.BackgroundTransparency = 1
    root.Parent = parent
    local context, closed, busy = nil, false, false
    local voice = Hydra.SoundEngine.new(resources)
    voice:play("audio/sfx/Parrot.wav")
    local function close()
        if closed then
            return
        end
        closed = true
        voice:destroy()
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
