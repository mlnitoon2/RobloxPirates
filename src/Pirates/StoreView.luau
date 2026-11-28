local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")

local Products = require(script.Parent.DevProducts)
local Passes = require(script.Parent.Gamepasses)
local CodesView = require(script.Parent.CodesView)
local Widgets = require(script.Parent.Widgets)

local NativeGeometry = require(script.Parent.NativeGeometry)
local StoreView = {}

local SCREEN_WIDTH = 640
local SCREEN_HEIGHT = 400
local ITEM_WIDTH = SCREEN_WIDTH * 0.2
local ITEM_HEIGHT = SCREEN_HEIGHT * 0.23
local MENU_SHEET = "xml_resources/rp_menu.xml"
local ROBUX_ICON = ""

local tabs = {
    { name = "Blueprints", icon = "shop_tab_blueprints" },
    { name = "Inventory", icon = "shop_tab_inventory" },
    { name = "Misc", icon = "shop_tab_misc" },
    { name = "Settings", icon = "shop_tab_free" },
    { name = "Gamepasses", icon = "shop_tab_misc" },
    { name = "Gold", icon = "shop_tab_gold" },
    { name = "Diamonds", icon = "shop_tab_diamond" },
}

local function image(parent, resources, sheet, name, x, y, width, height, priority, flip)
    local cell = sheet and resources:cell(sheet, name) or resources:raw(name)

    if not cell or cell.w <= 0 or cell.h <= 0 or resources:image(cell.image) == "" then
        return false
    end

    local sprite = Hydra.Sprite.new(parent, resources)
    sprite:setCell(cell)
    local scale = math.min(width / (cell.ow or cell.w), height / (cell.oh or cell.h))
    sprite:pose(
        x + (width - (cell.ow or cell.w) * scale) / 2 + (flip and (cell.ow or cell.w) * scale or 0),
        y + (height - (cell.oh or cell.h) * scale) / 2,
        flip and -scale or scale,
        scale,
        0,
        1,
        priority
    )

    return true
end

local function nativeButton(parent, resources, name, spriteName, caption, x, y, w, h, callback)
    local button = Widgets.button(parent, name, caption, x, y, w, h, callback)
    if image(button, resources, MENU_SHEET, spriteName, 0, 0, w, h, 249, name == "LeftArrow") then
        button.BackgroundTransparency = 1
        button.TextTransparency = 1
        if caption ~= "" then
            local font = resources.data.fonts and resources.data.fonts.rp_font_title
            if font and resources:image(font.image) ~= "" then
                local text = Hydra.BitmapFont.new(button, resources, font)
                text:draw(
                    caption,
                    w,
                    h,
                    0.68,
                    false,
                    true,
                    "CENTER",
                    Color3.new(1, 1, 1),
                    250,
                    1,
                    true
                )
            else
                button.TextTransparency = 0
            end
        end
    end
    return button
end

local function bodyText(parent, resources, name, value, x, y, w, h, z, scale, multiline)
    local font = resources.data.fonts and resources.data.fonts.blue_highway
    if font and resources:image(font.image) ~= "" then
        local label = Hydra.BitmapFont.new(parent, resources, font)
        label.root.Name = name
        label.root.Position = UDim2.fromOffset(x, y)
        label.root.Size = UDim2.fromOffset(w, h)
        label:draw(
            value,
            w,
            h,
            scale or 1,
            multiline == true,
            true,
            "CENTER",
            Color3.new(1, 1, 1),
            z,
            1,
            true
        )
        return label
    end
    local label = Widgets.text(parent, name, value, x, y, w, h, z)
    label.Font = Enum.Font.SourceSans
    label.TextSize = math.floor(16 * (scale or 1))
    label.TextWrapped = multiline == true
    label.TextColor3 = Color3.new(1, 1, 1)
    return label
end

local function goldPrice(parent, resources, name, amount, prefix, x, y, w, h, z, textSize)
    local value = (prefix or "") .. tostring(amount)
    local iconSize = math.min(h, textSize + 2)
    local gap = 4
    local font = Enum.Font.GothamBold
    local function measure(text)
        return math.ceil(TextService:GetTextSize(text, textSize, font, Vector2.new(1000, h)).X)
    end
    local textWidth = measure(value)
    while textWidth + iconSize + gap > w and textSize > 9 do
        textSize -= 1
        textWidth = measure(value)
    end
    textWidth = math.min(textWidth, w - iconSize - gap)
    local startX = x + (w - iconSize - gap - textWidth) / 2
    local hasIcon = image(
        parent,
        resources,
        MENU_SHEET,
        "shop_tab_gold",
        startX,
        y + (h - iconSize) / 2,
        iconSize,
        iconSize,
        z
    )
    local label = Widgets.text(
        parent,
        name,
        hasIcon and value or (value .. " gold"),
        hasIcon and (startX + iconSize + gap) or x,
        y,
        hasIcon and textWidth or w,
        h,
        z
    )
    label.Font = font
    label.TextSize = textSize
    label.TextColor3 = Color3.new(1, 1, 1)
    label.BackgroundTransparency = 1
    label.TextStrokeTransparency = 0.65
    return label
end

local function backing(parent, resources, name, x, y, width, height, priority)
    local panel =
        Widgets.frame(parent, name, x, y, width, height, Color3.fromRGB(42, 59, 67), priority)
    local cell = resources:raw("gfx/menu/popup_bg.png")

    if cell and cell.w > 0 and resources:image(cell.image) ~= "" then
        panel.BackgroundTransparency = 1
        Hydra.NineSlice.new(
            panel,
            resources,
            cell,
            { left = 16, right = 16, top = 16, bottom = 16 },
            width,
            height,
            priority
        )
    end

    return panel
end

-- Concise pages, including the actual revival dice formula.
local topics = {
    {
        "Start",
        "shop_tab_blueprints",
        {
            {
                "First steps",
                "Build a wooden raft, add fighters and follow the quest book. Drag to pan; scroll or pinch to zoom.",
            },
            {
                "Building",
                "Buy blueprints once, then spend materials per build. Green outline means the position is free.",
            },
            {
                "Repairs",
                "Tap damaged equipment to repair it. Use Time Pieces to finish construction early.",
            },
        },
    },
    {
        "Salvage",
        "shop_tab_inventory",
        {
            {
                "Diving",
                "Steer left and right, collect gears and dodge mines. Collect the returned salvage from your diving unit.",
            },
            {
                "Materials",
                "Keep spare wood, metal and raft parts for repairs. More supplies are available in the shop.",
            },
            {
                "Gold and diamonds",
                "Gold buys blueprints and supplies. Exchange diamonds for gold in the Gold tab.",
            },
        },
    },
    {
        "Map",
        "shop_tab_misc",
        {
            {
                "Sailing",
                "Tap water to move. Safe waters prevent encounters. Sonar reveals matching captains for four seconds.",
            },
            {
                "Daring",
                "Keep your fleet repaired and travel in pirate waters to fill the Daring Meter.",
            },
            {
                "Fleet war",
                "Opt in on the map to risk every exposed raft section. Only other opted-in captains can engage.",
            },
        },
    },
    {
        "Dice",
        "rp_help",
        {
            {
                "How dice work",
                "Both captains choose their dice count. Each die rolls 1–6. Higher rolls deal damage; equal rolls tie.",
            },
            {
                "Damage example",
                "Your 6 versus their 2 = 4 pips × 30 = 120 BP to their side. Losing by 4 pips can cost you 120 BP.",
            },
            {
                "Unequal pools",
                "Unpaired dice face a neutral 3. A 5 deals 60 BP; a 1 can backfire for 60 BP. Auto uses the maximum.",
            },
        },
    },
    {
        "Combat",
        "rp_help",
        {
            {
                "Engage",
                "Choose your own armed raft. Your opponent picks theirs. Win by disabling enemy fighters.",
            },
            {
                "Strategy",
                "Spread fighters between sections. Compare enemy BP. More dice can increase both damage and exposure.",
            },
            {
                "Retreat",
                "Stop auto attacks or retreat before repairs become too costly. Whole-fleet battles risk all exposed sections.",
            },
        },
    },
    {
        "Options",
        "rp_sound_on",
        {
            { "Audio", "The right-side Options button controls sound and music independently." },
            {
                "Preferences",
                "Change battle mode outside an encounter. Normal battles use one section at a time.",
            },
            {
                "Logout",
                "Return to the title screen from the options tab; progress is stored by the server.",
            },
        },
    },
}

local function openHelp(parent, resources, onClose)
    local root = Widgets.frame(parent, "PirateHelp", 0, 0, 640, 400, nil, 280)
    local capture = Widgets.button(root, "Capture", "", 0, 0, 640, 400, function() end)
    capture.BackgroundTransparency = 1
    capture.ZIndex = 280
    local panel = backing(root, resources, "HelpPanel", 38, 16, 564, 260, 281)
    bodyText(panel, resources, "Heading", "Pirate Handbook", 0, 7, 564, 29, 290, 1.2, false)
    local contents = Widgets.frame(panel, "Contents", 24, 42, 516, 210, nil, 286)
    local tabStrip = Widgets.frame(root, "HelpTabs", 38, 282, 564, 112, nil, 285)
    local closed = false
    local function close()
        if closed then
            return
        end
        closed = true
        root:Destroy()
        onClose()
    end
    local tabs = {}
    local function show(index)
        contents:ClearAllChildren()
        for i, tab in tabs do
            tab.BackgroundColor3 = i == index and Color3.fromRGB(77, 119, 64)
                or Color3.fromRGB(37, 57, 62)
        end
        for i, section in topics[index][3] do
            local y = (i - 1) * 69
            local heading = Widgets.text(contents, "Heading" .. i, section[1], 0, y, 516, 22, 291)
            heading.TextXAlignment = Enum.TextXAlignment.Left
            heading.TextColor3 = Color3.fromRGB(244, 205, 117)
            heading.TextSize = 18
            local body = Widgets.text(contents, "Text" .. i, section[2], 0, y + 23, 516, 44, 291)
            body.Font = Enum.Font.Gotham
            body.TextSize = 15
            body.TextWrapped = true
            body.TextColor3 = Color3.new(1, 1, 1)
            body.TextXAlignment = Enum.TextXAlignment.Left
            body.TextYAlignment = Enum.TextYAlignment.Top
        end
    end
    for i, topic in topics do
        local slot = Widgets.button(
            tabStrip,
            "HelpTab" .. i,
            "",
            ((i - 1) % 3) * 188,
            math.floor((i - 1) / 3) * 55,
            184,
            51,
            function()
                show(i)
            end
        )
        slot.ZIndex = 289
        tabs[i] = slot
        image(slot, resources, MENU_SHEET, topic[2], 6, 12, 25, 25, 290)
        local caption = Widgets.text(slot, "Caption", topic[1], 38, 0, 140, 51, 291)
        caption.TextSize = 16
        caption.TextWrapped = true
    end
    local back = nativeButton(root, resources, "Back", "btn_return", "", 563, 21, 33, 33, close)
    back.ZIndex = 320
    -- nativeButton was designed for the shop's lower Z range. Raise its artwork.
    for _, node in back:GetDescendants() do
        if node:IsA("GuiObject") then
            node.ZIndex += 72
        end
    end
    show(1)
    return { close = close }
end

local function makeEntries(catalogue, profile, tabName)
    local entries = {}
    local data = profile.data

    if tabName == "Blueprints" then
        local storeByName = {}

        for _, item in catalogue.static.store_items do
            if item.group_name == "blueprints" then
                storeByName[item.item_name] = item
            end
        end

        for _, blueprint in catalogue.static.blueprints do
            if blueprint.depricated ~= 0 then
                continue
            end

            local owned = table.find(data.blueprints, blueprint.blueprint_id) ~= nil
            local item = storeByName[blueprint.name]
            if not owned and blueprint.purchasable_at_zone > data.world.zone then
                continue
            end

            table.insert(entries, {
                name = blueprint.name,
                blueprint = blueprint,
                storeItem = item,
                sheet = blueprint.sheet_id,
                sprite = blueprint.image_id,
                owned = owned,
                locked = not owned and blueprint.purchasable_at_zone > data.world.zone,
                order = blueprint.display_order,
            })
        end

        table.sort(entries, function(left, right)
            return left.order < right.order
        end)
    elseif tabName == "Settings" then
        entries = {
            { name = "Help", setting = "help", sheet = "rp_menu.xml", sprite = "rp_help" },
            {
                name = "Codes",
                setting = "codes",
                sheet = "rp_menu.xml",
                sprite = "shop_tab_inventory",
            },
            {
                name = "Sound",
                setting = "sound",
                sheet = "rp_menu.xml",
                sprite = (data.settings and data.settings.sfx == 0) and "rp_sound_off"
                    or "rp_sound_on",
            },
            {
                name = "Logout",
                setting = "logout",
                sheet = "rp_menu.xml",
                sprite = "rp_store_logout",
            },
        }
    elseif tabName == "Gamepasses" then
        for _, pass in Passes do
            table.insert(entries, {
                name = pass.Name,
                pass = pass,
                sheet = "rp_menu.xml",
                sprite = "shop_tab_misc",
                owned = (data.perks or {})[pass.Key] == true
                    or Players.LocalPlayer:GetAttribute("PiratesPass_" .. pass.Key) == true,
            })
        end
    elseif tabName == "Inventory" then
        for _, material in catalogue.static.materials do
            table.insert(entries, {
                name = material.material_id == 9 and "Fast Clock" or material.name,
                material = material,
                sheet = material.sheet_id,
                sprite = material.image_id,
                amount = data.materials[tostring(material.material_id)] or 0,
                order = material.display_order,
            })
        end

        table.sort(entries, function(left, right)
            return left.order < right.order
        end)
    else
        for _, item in catalogue.static.store_items do
            local group = string.lower(item.group_name)
            local matches = (tabName == "Misc" and group == "misc")
                or (tabName == "Gold" and group == "gold")
                or (tabName == "Diamonds" and group == "diamonds")
                or (tabName == "Free" and group == "free")

            if matches then
                table.insert(entries, {
                    name = item.item_title,
                    storeItem = item,
                    sheet = item.sheet_id,
                    sprite = item.image_id,
                    locked = item.currency_id == 11 and group ~= "gold",
                })
            end
        end
    end

    local productIndex = 1
    for _, product in Products do
        if (product.Tab or "Diamonds") == tabName then
            table.insert(entries, productIndex, {
                name = product.Name,
                product = product,
                sheet = "rp_menu.xml",
                sprite = product.Sprite or "shop_tab_diamond",
            })
            productIndex += 1
        end
    end
    return entries
end

function StoreView.open(
    parent,
    resources,
    initialTab,
    profile,
    catalogue,
    onClose,
    onSelect,
    _onAttack,
    onLogout
)
    local frame = Widgets.frame(
        parent,
        "TabbedStore",
        0,
        0,
        SCREEN_WIDTH,
        SCREEN_HEIGHT,
        Color3.new(0, 0, 0),
        200
    )
    frame.BackgroundTransparency = 1
    local dismiss = Instance.new("TextButton")
    dismiss.Name = "DismissBacking"
    dismiss.Size = UDim2.fromScale(1, 1)
    dismiss.Text = ""
    dismiss.BackgroundTransparency = 1
    dismiss.ZIndex = 201
    dismiss.Parent = frame

    -- The original tabbed_menu_* XML uses a quarter-screen bottom shelf and
    -- TabbedMenuItem instances sized to 20% x 23% of the display.
    local shelf = backing(frame, resources, "ItemShelf", -16, 300, 672, 100, 210)
    local details = backing(frame, resources, "SelectedItem", 108, 87, 424, 151, 214)
    local status = Widgets.text(frame, "Status", "", 95, 241, 450, 27, 245)
    local tabStrip = Widgets.frame(frame, "Tabs", 0, 236, 640, 64, nil, 220)
    local tabFrames, currencyLabels = {}, {}
    tabStrip.ClipsDescendants = true

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = "ItemList"
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.Size = UDim2.fromOffset(586, ITEM_HEIGHT)
    scroll.Position = UDim2.fromOffset(27, 305)
    scroll.ScrollingDirection = Enum.ScrollingDirection.X
    scroll.ScrollBarThickness = 0
    scroll.ClipsDescendants = true
    scroll.ZIndex = 222
    scroll.Parent = frame

    local activeTab = initialTab == "Shop" and "Blueprints" or initialTab
    local activeEntries = {}
    local selectedIndex = 1
    local closed = false
    local busy = false
    local confirming = false
    local rewardShowing = false
    local audio = Hydra.SoundEngine.new(resources)
    local profileConnection
    local show
    local refreshDetails
    local helpView
    local robuxPrices = {}
    local pendingPrices = {}

    local function bindRobuxPrice(entry, label, prefix)
        local id = tonumber(
            entry.product and entry.product.DevProductID or (entry.pass and entry.pass.GamePassID)
        )
        local infoType = entry.product and Enum.InfoType.Product or Enum.InfoType.GamePass
        local key = infoType.Name .. ":" .. tostring(id)
        prefix = prefix or ""

        local function update(price)
            if not closed and label:IsDescendantOf(frame) then
                label.Text = prefix
                    .. ROBUX_ICON
                    .. " "
                    .. (price ~= nil and tostring(price) or "—")
            end
        end

        if robuxPrices[key] ~= nil then
            update(robuxPrices[key])
            return
        end

        label.Text = prefix .. ROBUX_ICON .. " ..."
        if pendingPrices[key] then
            table.insert(pendingPrices[key], update)
            return
        end

        pendingPrices[key] = { update }
        task.spawn(function()
            local ok, info = pcall(function()
                return MarketplaceService:GetProductInfoAsync(id, infoType)
            end)
            local price = ok and type(info) == "table" and tonumber(info.PriceInRobux) or nil
            if price ~= nil then
                robuxPrices[key] = price
            end
            local callbacks = pendingPrices[key]
            pendingPrices[key] = nil
            for _, callback in callbacks do
                callback(price)
            end
        end)
    end

    local function openHandbook()
        if helpView or closed then
            return
        end
        frame.Visible = false
        helpView = openHelp(parent, resources, function()
            helpView = nil
            if not closed then
                frame.Visible = true
            end
        end)
    end

    local function openCodes()
        if helpView or closed then
            return
        end
        frame.Visible = false
        helpView = CodesView.open(parent, resources, profile, catalogue, function()
            helpView = nil
            if not closed then
                frame.Visible = true
                show(activeTab, true)
            end
        end)
    end
    local function close()
        if closed then
            return
        end

        closed = true
        if helpView then
            helpView.close()
        end
        if profileConnection then
            profileConnection:Disconnect()
        end
        audio:destroy()
        frame:Destroy()
        onClose()
    end

    dismiss.Activated:Connect(close)

    local function currencyName(id)
        local material = catalogue.materials[id]
        return material and material.name or "currency"
    end

    local function purchase(entry)
        if busy or closed or not entry.storeItem or entry.locked then
            return
        end

        audio:play("audio/sfx/menu_button_down.wav")
        if not confirming then
            confirming = true
            refreshDetails()
            return
        end

        busy = true
        confirming = false
        local success, message, result =
            profile:request("purchase_item", { itemname = entry.storeItem.item_name })
        busy = false
        if closed then
            return
        end
        if not success then
            show(activeTab, true)
            status.Text = message
            warn("Purchase:", message)
        elseif result and result.materials and next(result.materials) then
            rewardShowing = true
            details.Visible = false
            scroll.Visible = false
            local block =
                Widgets.frame(frame, "RewardBlocker", 0, 0, 640, 400, Color3.new(0, 0, 0), 380)
            block.BackgroundTransparency = 0.4
            block.Active = true
            local reward = backing(frame, resources, "CollectedMaterials", 112, 90, 416, 210, 390)
            bodyText(reward, resources, "Title", "Materials collected", 0, 8, 416, 34, 400, 1, true)
            local keys = {}
            for k in result.materials do
                table.insert(keys, k)
            end
            table.sort(keys, function(a, b)
                return tonumber(a) < tonumber(b)
            end)
            for i, key in keys do
                local mat = catalogue.materials[tonumber(key)]
                local x = 15 + (i - 1) % 4 * 99
                local y = 45 + math.floor((i - 1) / 4) * 55
                if mat then
                    image(reward, resources, mat.sheet_id, mat.image_id, x, y, 42, 40, 400)
                end
                bodyText(
                    reward,
                    resources,
                    "Amount" .. i,
                    "+" .. tostring(result.materials[key]),
                    x + 42,
                    y,
                    54,
                    40,
                    401,
                    0.85,
                    false
                )
            end
            local button = nativeButton(
                reward,
                resources,
                "CollectedOK",
                "btn_long_blue",
                "OK",
                142,
                163,
                132,
                38,
                function()
                    close()
                end
            )
            button.ZIndex = 405
            for _, child in button:GetDescendants() do
                if child:IsA("GuiObject") then
                    child.ZIndex = 406
                end
            end
        elseif success then
            close()
        end
    end

    refreshDetails = function()
        details:ClearAllChildren()

        local cell = resources:raw("gfx/menu/popup_bg.png")
        if cell and cell.w > 0 and resources:image(cell.image) ~= "" then
            Hydra.NineSlice.new(
                details,
                resources,
                cell,
                { left = 16, right = 16, top = 16, bottom = 16 },
                424,
                151,
                214
            )
        end

        local entry = activeEntries[selectedIndex]
        if not entry then
            details.Visible = false
            return
        end

        details.Visible = true
        local closeCell = resources:cell(MENU_SHEET, "btn_close")
        if closeCell then
            local dismiss = Widgets.button(details, "DismissItem", "", 0, 0, 30, 30, function()
                selectedIndex = 0
                refreshDetails()
            end)
            dismiss.BackgroundTransparency = 1
            dismiss.ZIndex = 252
            image(dismiss, resources, MENU_SHEET, "btn_close", 0, 0, 30, 30, 251)
        end
        local font = resources.data.fonts and resources.data.fonts.rp_font_title
        if font and resources:image(font.image) ~= "" then
            local name = Hydra.BitmapFont.new(details, resources, font)
            name.root.Position = UDim2.fromOffset(entry.blueprint and 15 or 12, 4)
            name.root.Size = UDim2.fromOffset(entry.blueprint and 210 or 400, 26)
            name:draw(
                entry.name,
                entry.blueprint and 210 or 400,
                26,
                0.85,
                false,
                true,
                "CENTER",
                Color3.new(1, 1, 1),
                240,
                1,
                true
            )
        else
            Widgets.text(details, "Name", entry.name, 12, 4, 400, 26, 240)
        end
        image(
            details,
            resources,
            "xml_resources/" .. entry.sheet,
            entry.sprite,
            entry.blueprint and 40 or 12,
            35,
            entry.blueprint and 152 or 110,
            entry.blueprint and 67 or 92,
            235
        )

        local actionLabel
        local action
        local actionGoldPrice
        local actionGoldPrefix

        if entry.setting then
            local description = entry.setting == "help"
                    and "Build and arm your raft, dive for salvage, and sail into Pirate Waters to battle other captains."
                or entry.setting == "sound" and "Toggle sound effects. Use Options to adjust music and sound volume."
                or entry.setting == "codes" and "Enter a promotional code to collect free supplies."
                or "Return to the title screen."
            bodyText(
                details,
                resources,
                "Description",
                description,
                132,
                34,
                280,
                70,
                240,
                0.85,
                true
            )
            if entry.setting == "sound" then
                actionLabel = (profile.data.settings or {}).sfx == 0 and "Turn sound on"
                    or "Turn sound off"
                action = function()
                    if busy then
                        return
                    end
                    busy = true
                    local settings = profile.data.settings or {}
                    local ok = profile:request(
                        "gs_settings",
                        { sfx = settings.sfx == 0 and 100 or 0, music = settings.music or 100 }
                    )
                    busy = false
                    if ok and not closed then
                        show(activeTab, true)
                    end
                end
            elseif entry.setting == "codes" then
                actionLabel = "Enter code"
                action = openCodes
            elseif entry.setting == "logout" then
                actionLabel = "Logout"
                action = function()
                    close()
                    if onLogout then
                        onLogout()
                    end
                end
            else
                actionLabel = "Open Help"
                action = openHandbook
            end
        elseif entry.blueprint then
            local blueprint = entry.blueprint
            local definition = catalogue.objects[blueprint.object_id]
            local requirements = {}
            local footprintName = string.format("footprint_%03d", blueprint.footprint_index or 0)
            image(
                details,
                resources,
                "xml_resources/rp_footprint.xml",
                footprintName,
                244,
                6,
                72,
                64,
                238
            )

            for index = 1, 4 do
                local id = blueprint["material_" .. index]
                local amount = blueprint["material_" .. index .. "_amount"]

                if id and id > 0 and amount and amount > 0 then
                    local balance = profile.data.materials[tostring(id)] or 0
                    table.insert(requirements, { id = id, balance = balance, amount = amount })
                end
            end

            image(details, resources, MENU_SHEET, "btn_battlepoints", 327, 6, 82, 64, 238)
            bodyText(
                details,
                resources,
                "BP",
                "+" .. tostring(definition and definition.bp or 0) .. "BP",
                327,
                27,
                82,
                24,
                245,
                0.85,
                false
            )
            local affordable = true
            local totalMissing = 0
            for index, requirement in requirements do
                local material = catalogue.materials[requirement.id]
                local x = 219 + (index - 1) * 48
                if material then
                    image(
                        details,
                        resources,
                        material.sheet_id,
                        material.image_id,
                        x,
                        97,
                        44,
                        42,
                        240
                    )
                    local missing = math.max(0, requirement.amount - requirement.balance)
                    totalMissing += missing * (material.gold_cost or 1)
                    affordable = affordable and missing == 0
                end
                local count = Widgets.text(
                    details,
                    "Requirement" .. index,
                    tostring(requirement.amount),
                    x,
                    77,
                    44,
                    20,
                    245
                )
                count.TextColor3 = requirement.balance >= requirement.amount and Color3.new(1, 1, 1)
                    or Color3.fromRGB(245, 61, 47)
            end
            local seconds = blueprint.build_seconds or 0
            local duration = NativeGeometry.timeString(seconds)
            if entry.owned then
                if affordable then
                    actionLabel = "Build It - " .. duration
                    action = function()
                        if definition then
                            onSelect(definition)
                            close()
                        end
                    end
                else
                    local goldRequired = 0
                    local missingNonGold = 0
                    for _, requirement in requirements do
                        if requirement.id == 4 then
                            goldRequired += requirement.amount
                        else
                            local mat = catalogue.materials[requirement.id]
                            missingNonGold += math.max(0, requirement.amount - requirement.balance) * (mat and mat.gold_cost or 0)
                        end
                    end
                    actionLabel = missingNonGold > 0
                            and ((confirming and "Confirm " or "Materials ") .. missingNonGold .. " gold")
                        or "Not enough gold"
                    if missingNonGold > 0 then
                        actionGoldPrice = missingNonGold
                        actionGoldPrefix = confirming and "Confirm " or "Materials "
                    end
                    if
                        missingNonGold > 0
                        and (profile.data.materials["4"] or 0) >= missingNonGold + goldRequired
                    then
                        action = function()
                            if busy then
                                return
                            end
                            if not confirming then
                                confirming = true
                                refreshDetails()
                                return
                            end
                            busy = true
                            local ok, message = profile:request(
                                "gs_buy_build_materials",
                                { blueprint_id = blueprint.blueprint_id }
                            )
                            busy = false
                            if closed then
                                return
                            end
                            confirming = false
                            if ok then
                                close()
                            else
                                status.Text = message
                            end
                        end
                    end
                end
            elseif entry.locked then
                actionLabel = "Unlocks in zone " .. blueprint.purchasable_at_zone
            elseif entry.storeItem then
                actionLabel = (confirming and "Confirm blueprint: " or "Buy blueprint: ")
                    .. entry.storeItem.price
                    .. " "
                    .. currencyName(entry.storeItem.currency_id)
                if tonumber(entry.storeItem.currency_id) == 4 then
                    actionGoldPrice = entry.storeItem.price
                    actionGoldPrefix = confirming and "Confirm blueprint: " or "Buy blueprint: "
                end
                action = function()
                    purchase(entry)
                end
            end
        elseif entry.material then
            bodyText(
                details,
                resources,
                "Balance",
                tostring(entry.amount),
                130,
                48,
                284,
                38,
                240,
                1,
                false
            )
        elseif entry.pass then
            local pass = entry.pass
            bodyText(
                details,
                resources,
                "Description",
                entry.owned and "You own this gamepass." or "Permanent captain upgrade.",
                132,
                34,
                280,
                48,
                240,
                0.9,
                true
            )
            local info = nativeButton(
                details,
                resources,
                "Info",
                "btn_long_blue",
                "Info",
                15,
                112,
                105,
                35,
                function()
                    status.Text = pass.Description
                    bodyText(
                        details,
                        resources,
                        "PassInfo",
                        pass.Description,
                        132,
                        62,
                        280,
                        45,
                        245,
                        0.85,
                        true
                    )
                end
            )
            actionLabel = entry.owned and "Owned" or "Buy"
            if not entry.owned then
                action = function()
                    local ok = pcall(
                        MarketplaceService.PromptGamePassPurchase,
                        MarketplaceService,
                        Players.LocalPlayer,
                        pass.GamePassID
                    )
                    if not ok then
                        status.Text = "Purchase unavailable"
                    end
                end
            end
        elseif entry.product then
            local grants = entry.product.Grants
                or (entry.product.Amount and { ["11"] = entry.product.Amount })
                or {}
            local lines = {}
            local keys = {}
            for id in grants do
                table.insert(keys, id)
            end
            table.sort(keys, function(a, b)
                return tonumber(a) < tonumber(b)
            end)
            for _, id in keys do
                local material = catalogue.materials[tonumber(id)]
                table.insert(
                    lines,
                    tostring(grants[id]) .. " " .. (material and material.name or id)
                )
            end
            local description = entry.product.RepairAll
                    and "Fully repair all existing rafts and equipment. Does not finish construction. Delivered outside battle."
                or table.concat(lines, ", ")
            if (entry.product.Tab or "Diamonds") == "Diamonds" then
                description ..= ". Exchange diamonds for gold in the Gold tab."
            end
            bodyText(
                details,
                resources,
                "Description",
                description,
                132,
                34,
                280,
                70,
                240,
                0.9,
                true
            )
            actionLabel = "Buy"
            action = function()
                if busy or closed then
                    return
                end
                busy = true
                local ok, err = pcall(function()
                    MarketplaceService:PromptProductPurchase(
                        Players.LocalPlayer,
                        entry.product.DevProductID
                    )
                end)
                busy = false
                if not ok then
                    status.Text = "Purchase unavailable"
                    warn(err)
                end
            end
        elseif entry.storeItem then
            bodyText(
                details,
                resources,
                "Description",
                entry.storeItem.item_desc or entry.name,
                132,
                34,
                280,
                57,
                240,
                0.85,
                true
            )
            actionLabel = entry.locked and "Unavailable"
                or (
                    (confirming and "Confirm " or "Buy ")
                    .. entry.storeItem.price
                    .. " "
                    .. currencyName(entry.storeItem.currency_id)
                )
            if not entry.locked then
                if tonumber(entry.storeItem.currency_id) == 4 then
                    actionGoldPrice = entry.storeItem.price
                    actionGoldPrefix = confirming and "Confirm " or "Buy "
                end
                action = function()
                    purchase(entry)
                end
            end
        end

        if actionLabel then
            local robuxPurchase = (entry.product or entry.pass) and not entry.owned
            local button = nativeButton(
                details,
                resources,
                "Action",
                entry.blueprint
                        and entry.owned
                        and action
                        and actionLabel:sub(1, 8) == "Build It"
                        and "btn_long_green"
                    or "btn_long_blue",
                (robuxPurchase or actionGoldPrice ~= nil) and "" or actionLabel,
                entry.blueprint and 15 or 133,
                112,
                entry.blueprint and 195 or 270,
                35,
                action or function() end
            )
            button.Interactable = action ~= nil
            if robuxPurchase then
                local priceLabel = Widgets.text(button, "RobuxPrice", "", 0, 0, 270, 35, 250)
                priceLabel.Font = Enum.Font.GothamBold
                priceLabel.TextSize = 17
                priceLabel.TextColor3 = Color3.new(1, 1, 1)
                priceLabel.TextStrokeTransparency = 0.65
                priceLabel.BackgroundTransparency = 1
                bindRobuxPrice(entry, priceLabel, "Buy ")
            elseif actionGoldPrice ~= nil then
                goldPrice(
                    button,
                    resources,
                    "GoldPrice",
                    actionGoldPrice,
                    actionGoldPrefix,
                    5,
                    0,
                    (entry.blueprint and 195 or 270) - 10,
                    35,
                    250,
                    16
                )
            end
        end
    end

    show = function(tabName, keepSelection)
        if closed or rewardShowing then
            return
        end

        local previous = keepSelection and activeEntries[selectedIndex]
        local previousOffset = keepSelection and scroll.CanvasPosition.X or 0
        activeTab = tabName
        confirming = false
        activeEntries = makeEntries(catalogue, profile, activeTab)
        selectedIndex = 1

        if previous then
            for index, entry in activeEntries do
                if entry.name == previous.name then
                    selectedIndex = index
                    break
                end
            end
        end

        scroll:ClearAllChildren()
        scroll.CanvasSize = UDim2.fromOffset(#activeEntries * ITEM_WIDTH, ITEM_HEIGHT)
        scroll.CanvasPosition = Vector2.new(
            math.min(
                previousOffset,
                math.max(
                    0,
                    #activeEntries * ITEM_WIDTH
                        - (
                            scroll.AbsoluteWindowSize.X
                            / math.max(0.001, frame.AbsoluteSize.X / SCREEN_WIDTH)
                        )
                )
            ),
            0
        )

        for index, entry in activeEntries do
            local item = Widgets.frame(
                scroll,
                "Item" .. index,
                (index - 1) * ITEM_WIDTH,
                0,
                ITEM_WIDTH - 4,
                ITEM_HEIGHT - 4,
                nil,
                225
            )
            image(
                item,
                resources,
                "xml_resources/" .. entry.sheet,
                entry.sprite,
                16,
                3,
                ITEM_WIDTH - 36,
                55,
                230
            )
            bodyText(
                item,
                resources,
                "Name",
                entry.name,
                0,
                58,
                ITEM_WIDTH - 4,
                17,
                235,
                0.7,
                false
            )

            local price = entry.setting and ""
                or entry.owned and "Owned"
                or entry.amount ~= nil and tostring(entry.amount)
                or (entry.product or entry.pass) and ""
                or entry.locked and "Locked"
                or entry.storeItem and tostring(entry.storeItem.price)
                or ""
            if (entry.product or entry.pass) and not entry.owned then
                local label = Widgets.text(item, "Price", price, 0, 73, ITEM_WIDTH - 4, 14, 235)
                label.Font = Enum.Font.GothamBold
                label.TextSize = 13
                label.TextColor3 = Color3.new(1, 1, 1)
                bindRobuxPrice(entry, label)
            elseif
                not entry.owned
                and not entry.locked
                and entry.storeItem
                and tonumber(entry.storeItem.currency_id) == 4
            then
                goldPrice(
                    item,
                    resources,
                    "Price",
                    entry.storeItem.price,
                    "",
                    0,
                    73,
                    ITEM_WIDTH - 4,
                    14,
                    235,
                    13
                )
            else
                bodyText(
                    item,
                    resources,
                    "Price",
                    price,
                    0,
                    73,
                    ITEM_WIDTH - 4,
                    14,
                    235,
                    0.7,
                    false
                )
            end

            local selectButton = Widgets.button(
                item,
                "Select",
                "",
                0,
                0,
                ITEM_WIDTH - 4,
                ITEM_HEIGHT - 4,
                function()
                    if entry.setting == "codes" then
                        openCodes()
                        return
                    end
                    if entry.setting == "help" then
                        openHandbook()
                        return
                    end
                    if entry.setting == "logout" then
                        close()
                        if onLogout then
                            onLogout()
                        end
                        return
                    end
                    selectedIndex = index
                    confirming = false
                    refreshDetails()
                end
            )
            selectButton.BackgroundTransparency = 1
        end

        status.Text = ""
        for name, label in currencyLabels do
            local id = name == "Gold" and "4" or "11"
            local amount = tostring(profile.data.materials[id] or 0)
            if type(label) == "table" then
                label:draw(
                    amount,
                    70,
                    32,
                    1,
                    false,
                    true,
                    "CENTER",
                    Color3.new(1, 1, 1),
                    251,
                    1,
                    true
                )
            else
                label.Text = amount
            end
        end
        for name, tab in tabFrames do
            local y = name == activeTab and 0 or 14
            tab.Position = UDim2.fromOffset(tab.Position.X.Offset, y)
        end
        refreshDetails()
    end

    for index, tab in tabs do
        local currency = tab.name == "Gold" or tab.name == "Diamonds"
        local x = currency and (tab.name == "Gold" and 366 or 490) or (index - 1) * 52 + 8
        local w = currency and 118 or 49
        local tabFrame = backing(tabStrip, resources, tab.name .. "Tab", x, 14, w, 88, 223)
        tabFrames[tab.name] = tabFrame
        -- The MenuTabCurrency icon is right-aligned with the amount to its left.
        image(tabFrame, resources, MENU_SHEET, tab.icon, currency and w - 49 or 2, 3, 45, 40, 249)
        if tab.name == "Gamepasses" then
            local label = Widgets.text(tabFrame, "PassLabel", "Passes", 0, 38, w, 18, 253)
            label.TextSize = 10
        end
        if currency then
            local font = resources.data.fonts and resources.data.fonts.blue_highway
            if font and resources:image(font.image) ~= "" then
                local label = Hydra.BitmapFont.new(tabFrame, resources, font)
                label.root.Position = UDim2.fromOffset(0, 7)
                label.root.Size = UDim2.fromOffset(70, 32)
                currencyLabels[tab.name] = label
            else
                local label = Widgets.text(tabFrame, "Amount", "", 0, 7, 70, 32, 251)
                label.Font = Enum.Font.SourceSans
                label.TextSize = 14
                currencyLabels[tab.name] = label
            end
        end
        local tabButton = Widgets.button(tabFrame, tab.name, "", 0, 0, w, 60, function()
            if busy then
                return
            end
            show(tab.name, false)
        end)
        tabButton.BackgroundTransparency = 1
        tabButton.ZIndex = 255
    end
    nativeButton(frame, resources, "Back", "btn_return", "", 291, 248, 58, 49, close)
    nativeButton(frame, resources, "LeftArrow", "shop_arrow", "", 2, 330, 25, 32, function()
        scroll.CanvasPosition =
            Vector2.new(math.max(0, scroll.CanvasPosition.X - ITEM_WIDTH * 2), 0)
    end)
    nativeButton(frame, resources, "RightArrow", "shop_arrow", "", 613, 330, 25, 32, function()
        scroll.CanvasPosition = Vector2.new(
            math.min(
                math.max(
                    0,
                    scroll.CanvasSize.X.Offset
                        - (
                            scroll.AbsoluteWindowSize.X
                            / math.max(0.001, frame.AbsoluteSize.X / SCREEN_WIDTH)
                        )
                ),
                scroll.CanvasPosition.X + ITEM_WIDTH * 2
            ),
            0
        )
    end)

    profileConnection = profile.changed.Event:Connect(function()
        if not closed and not busy and not rewardShowing then
            show(activeTab, true)
        end
    end)

    local passConnection = MarketplaceService.PromptGamePassPurchaseFinished:Connect(
        function(player, _, purchased)
            if player == Players.LocalPlayer and purchased and not closed then
                task.defer(function()
                    if not closed then
                        profile:request("refresh_perks", {})
                        show(activeTab, true)
                    end
                end)
            end
        end
    )
    frame.Destroying:Connect(function()
        passConnection:Disconnect()
    end)
    show(activeTab, false)
    return { close = close }
end

return StoreView
