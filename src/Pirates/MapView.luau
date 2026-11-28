local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Hydra = require(ReplicatedStorage.Hydra)
local Menu = require(script.Parent.OriginalMenu)
local Widgets = require(script.Parent.Widgets)
local MapView = {}
local SHEET = "xml_resources/rp_menu.xml"
local zoneIcons =
    { "SAILORS_SEA", "THE_BIG_BLUE", "DAVEY_JONES_DOORSTEP", "MERMAIDS_BALL", "NESSIES_PALACE" }

local function frame(parent, name, w, h, x, y, z)
    local node = Instance.new("Frame")
    node.Name = name
    node.BackgroundTransparency = 1
    node.BorderSizePixel = 0
    node.Size = UDim2.fromOffset(w, h)
    node.Position = UDim2.fromOffset(x, y)
    node.ZIndex = z
    node.Parent = parent
    return node
end

local function touch(parent, name, w, h, x, y, z, callback)
    local node = Instance.new("TextButton")
    node.Name = name
    node.Text = ""
    node.BackgroundTransparency = 1
    node.BorderSizePixel = 0
    node.Size = UDim2.fromOffset(w, h)
    node.Position = UDim2.fromOffset(x, y)
    node.ZIndex = z
    node.Parent = parent
    node.Activated:Connect(callback)
    return node
end

local function setArt(node, resources, name, spriteName)
    local c = Menu.child(node, name)
    local cell = assert(resources:cell(SHEET, spriteName), "Missing map cell " .. spriteName)
    c.props = {
        sheetName = SHEET,
        spriteName = spriteName,
        width = cell.ow or cell.w,
        height = cell.oh or cell.h,
        visible = 1,
    }
    return cell, c
end

function MapView.open(parent, resources, _kind, profile, catalogue, onClose, _onSelect, onAttack)
    local root = frame(parent, "OriginalPirateMap", 640, 400, 0, 0, 200)
    root.BackgroundTransparency = 0
    root.BackgroundColor3 = Color3.fromRGB(30, 143, 133)
    local mapRoot = frame(root, "MapTiles", 640, 400, 0, 0, 201)
    local context, dialog
    local shade
    local function shadeDialog()
        if shade then
            shade:Destroy()
        end
        shade = Hydra.Canvas.modalShade(root, 359, 0.48)
    end
    local viewportConnections = {}
    local animations = {}
    local sonar = {}
    local worldShips = {}
    local scannedZone
    local scanGeneration = 0
    local scanExpires = 0
    local sonarCount
    local modeButton, modeArt
    local attack
    local busy, closed = false, false
    local sfx = Hydra.SoundEngine.new(resources)
    local function clearMap()
        for _, a in animations do
            a:destroy()
        end
        table.clear(animations)
        mapRoot:ClearAllChildren()
    end
    local function closeDialog()
        if shade then
            shade:Destroy()
            shade = nil
        end
        if dialog then
            dialog:destroy()
            dialog = nil
        end
    end
    local function close()
        if closed then
            return
        end
        closed = true
        sfx:destroy()
        for _, connection in viewportConnections do
            connection:Disconnect()
        end
        table.clear(viewportConnections)
        closeDialog()
        if context then
            context:destroy()
            context = nil
        end
        clearMap()
        root:Destroy()
        onClose()
    end
    local render
    local function request(command, params)
        if closed or busy then
            return false
        end
        busy = true
        if command ~= "world_map" then
            sfx:play("audio/sfx/menu_button_down.wav")
        end
        local ok, message, result = profile:request(command, params)
        busy = false
        if closed then
            return false
        end
        if ok then
            if command == "ping_sonar" then
                scannedZone = profile.data.world.zone
                sonar = result and result.infos or {}
                worldShips = sonar
                scanGeneration += 1
                local generation = scanGeneration
                local seconds = result and result.sonar_seconds or 4
                scanExpires = os.clock() + seconds
                task.delay(seconds, function()
                    if not closed and generation == scanGeneration then
                        local bosses = {}
                        for _, row in worldShips do
                            if row.boss then
                                table.insert(bosses, row)
                            end
                        end
                        worldShips = bosses
                        sonar = {}
                        scannedZone = nil
                        render()
                    end
                end)
            elseif command == "world_map" or command == "gs_map_move" then
                local known = {}
                for _, row in sonar do
                    known[row.user_id] = true
                end
                worldShips = {}
                for _, row in result and result.infos or {} do
                    if
                        row.boss or (scannedZone == profile.data.world.zone and known[row.user_id])
                    then
                        table.insert(worldShips, row)
                    end
                end
            end
            if sonarCount then
                sonarCount.Text = tostring(profile.data.materials["12"] or 0)
            end
            if command == "zone_goto" or command == "set_fleet_battle" then
                table.clear(sonar)
                worldShips = result and result.infos or {}
                scannedZone = nil
                closeDialog()
            end
            render()
            if command == "gs_map_move" and result and result.encounter and attack then
                attack(result.encounter)
            end
        else
            warn("Raft Pirates map:", message)
        end
        return ok
    end

    local function quickTravel()
        closeDialog()
        local source = resources:menu("menus/tabbed_menu_maps.xml")
        local template = resources.data.templates.TabbedMenuItem
        if not source or not template then
            warn("Missing tabbed_menu_maps.xml")
            return
        end
        -- Original quarter-screen shelf and TabbedMenuItem template dimensions.
        local definition = { children = {} }
        local backing = Menu.copy(Menu.child(source, "backing"))
        Menu.setSize(backing, 640, 400)
        local shade = Menu.child(backing, "Sprite")
        shade.props =
            { spriteName = "gfx/menu/menu_overlay", width = 640, height = 400, visible = 0 }
        shade.children = {}
        table.insert(definition.children, backing)
        local bg = Menu.copy(Menu.child(source, "bg"))
        Menu.setSize(bg, 672, 100)
        Menu.child(bg, "Sprite").props = {
            spriteName = "gfx/menu/popup_bg",
            width = 672,
            height = 100,
            topHeight = 16,
            bottomHeight = 16,
            leftWidth = 16,
            rightWidth = 16,
        }
        table.insert(definition.children, bg)
        local actions = { zOffset = 360, backing = closeDialog }
        for index, zone in catalogue.static.zones do
            local item = Menu.copy(template)
            item.tag = "element"
            item.attrs = { name = "Zone" .. index }
            Menu.setSize(item, 128, 92)
            table.insert(item.children, {
                tag = "position",
                attrs = { relativeTo = "SCREEN", hAnchor = "LEFT", vAnchor = "BOTTOM" },
                children = {},
            })
            table.insert(item.children, {
                tag = "orientation",
                attrs = {
                    hAnchor = "LEFT",
                    vAnchor = "BOTTOM",
                    xOffset = tostring((index - 1) * 128),
                    yOffset = "-2",
                    priority = "-20",
                },
                children = {},
            })
            local keep = {}
            for _, node in item.children do
                if
                    node.tag == "size"
                    or node.tag == "position"
                    or node.tag == "orientation"
                    or node.attrs.name == "itemImage"
                    or node.attrs.name == "itemName"
                    or node.attrs.name == "Touch"
                then
                    table.insert(keep, node)
                end
            end
            item.children = keep
            local art = Menu.child(item, "itemImage")
            local cell =
                assert(resources:cell(SHEET, zoneIcons[zone.id]), "Missing native zone icon")
            art.props = {
                sheetName = SHEET,
                spriteName = zoneIcons[zone.id],
                width = cell.ow,
                height = cell.oh,
                yOffset = -12,
                visible = 1,
            }
            local name = Menu.child(item, "itemName")
            name.props = {
                text = zone.display_name,
                font = "blue_highway",
                size = 0.8,
                pixelSize = 16,
                width = 124,
                height = 30,
                yOffset = 31,
                multiline = 1,
                alignment = 1,
                visible = 1,
            }
            table.insert(definition.children, item)
            actions[item.attrs.name] = function()
                if zone.id == profile.data.world.zone then
                    closeDialog()
                    return
                end
                request("zone_goto", { zoneid = zone.id })
            end
        end
        local success, mounted =
            pcall(Hydra.MenuRedux.mount, root, resources, definition, actions, 640, 400)
        if success then
            shadeDialog()
            dialog = mounted
        else
            warn("Native map travel menu:", mounted)
        end
    end

    local function mapMarker(map, compName, x, y)
        local group = (resources.data.animations or {})["xml_bin/anim_map_raft.bin"]
        local comp = group and group[compName]
        if not comp then
            return
        end
        local a = Hydra.AEAnim.new(map, resources, comp, group)
        a.scale = math.min(1, 30 / math.max(1, comp.width, comp.height))
        a.origin = Vector2.new(x - comp.width * a.scale / 2, y - comp.height * a.scale / 2)
        a.z = 240
        a:play(true)
        table.insert(animations, a)
    end
    attack = function(opponent)
        if opponent.safe == 1 or not onAttack or busy then
            return
        end
        busy = true
        local accepted = onAttack(opponent, not opponent.bot and not opponent.snapshot)
        busy = false
        if accepted then
            close()
        end
    end

    render = function()
        if closed then
            return
        end
        clearMap()
        local world = profile.data.world
        if modeButton then
            modeButton.Text = world.fleet_battle and "WHOLE FLEET  |  HIGH RISK"
                or "SINGLE RAFT  |  NORMAL"
            modeButton.BackgroundColor3 = world.fleet_battle and Color3.fromRGB(155, 49, 32)
                or Color3.fromRGB(44, 91, 67)
        end
        if modeArt then
            local cell =
                resources:cell(SHEET, world.fleet_battle and "btn_long_red" or "btn_long_green")
            if cell and resources:image(cell.image) ~= "" and modeArt:setCell(cell) then
                modeArt:pose(
                    204,
                    10,
                    232 / (cell.ow or cell.w),
                    32 / (cell.oh or cell.h),
                    0,
                    1,
                    354
                )
                modeButton.BackgroundTransparency = 1
            end
        end
        local zone = catalogue.zones[world.zone]
        local key = zone and zone.mapfile:match("([^/]+)%.tmx$")
        local data = key and (resources.data.maps or {})[key]
        if not data then
            warn("Original map missing:", key)
            return
        end
        data = table.clone(data)
        data.bakedImage = "gfx/map/flattened/" .. key .. ".png"
        local canvas = parent.Parent
        local w = canvas:GetAttribute("ViewportWidth") or 640
        local h = canvas:GetAttribute("ViewportHeight") or 400
        local scale =
            math.min(w / (data.width * data.tileWidth), h / (data.height * data.tileHeight))
        local map = Hydra.TileMap.mount(mapRoot, resources, data, scale)
        map.Size = UDim2.fromOffset(w, h)
        map.Position = UDim2.fromOffset((640 - w) / 2, (400 - h) / 2)
        local mapTouch = touch(map, "MapTouch", w, h, 0, 0, 235, function() end)
        mapTouch.InputBegan:Connect(function(input)
            if
                dialog
                or busy
                or (
                    input.UserInputType ~= Enum.UserInputType.MouseButton1
                    and input.UserInputType ~= Enum.UserInputType.Touch
                )
            then
                return
            end
            local relative = Vector2.new(input.Position.X, input.Position.Y)
                - mapTouch.AbsolutePosition
            local x = math.clamp(
                math.round(relative.X / math.max(1, mapTouch.AbsoluteSize.X) * 200 - 100),
                -95,
                95
            )
            local y = math.clamp(
                math.round(relative.Y / math.max(1, mapTouch.AbsoluteSize.Y) * 200 - 100),
                -95,
                95
            )
            request("gs_map_move", { map_x = x, map_y = y })
        end)
        local scanned = {}
        for _, pirate in sonar do
            scanned[pirate.user_id] = true
        end
        for _, pirate in worldShips do
            if pirate.zone == world.zone then
                local x, y = (pirate.map_x + 100) / 200 * w, (pirate.map_y + 100) / 200 * h
                local cell = pirate.boss
                        and resources:cell("xml_resources/texture_boss.xml", "boss_skull")
                    or resources:cell(SHEET, "sonar_enemy")
                if cell then
                    local sprite = Hydra.Sprite.new(map, resources)
                    sprite:setCell(cell)
                    local remaining = math.max(0, scanExpires - os.clock())
                    local scale = pirate.boss
                            and 30 / math.max(cell.ow or cell.w, cell.oh or cell.h)
                        or 1
                    sprite:pose(
                        x - 18,
                        y - 16,
                        scale,
                        scale,
                        0,
                        pirate.boss and 1 or math.min(1, remaining / 1.2),
                        242
                    )
                    if not pirate.boss then
                        TweenService
                            :Create(
                                sprite.gui,
                                TweenInfo.new(
                                    math.min(1.2, remaining),
                                    Enum.EasingStyle.Linear,
                                    Enum.EasingDirection.Out,
                                    0,
                                    false,
                                    math.max(0, remaining - 1.2)
                                ),
                                { ImageTransparency = 1 }
                            )
                            :Play()
                    end
                end
                local label = Instance.new("TextLabel")
                label.Name = "SonarPirate"
                label.BackgroundTransparency = 1
                label.Text = (pirate.vip and "[VIP] " or "")
                    .. (pirate.boss and "BOSS: " or "")
                    .. pirate.display_name
                    .. (pirate.snapshot and " (Ghost)" or "")
                    .. "\n"
                    .. pirate.battle_points
                    .. " BP"
                label.TextColor3 = (pirate.boss or pirate.vip) and Color3.fromRGB(255, 205, 95)
                    or Color3.new(1, 1, 1)
                label.Font = Enum.Font.SourceSansBold
                label.TextSize = 10
                label.TextXAlignment = Enum.TextXAlignment.Left
                label.Size = UDim2.fromOffset(112, 26)
                label.Position = UDim2.fromOffset(
                    math.clamp(x + 18, 0, math.max(0, w - 112)),
                    math.clamp(y - 13, 0, math.max(0, h - 26))
                )
                label.ZIndex = 244
                label.Parent = map
                local remaining = math.max(0, scanExpires - os.clock())
                label.TextTransparency = pirate.boss and 0 or 1 - math.min(1, remaining / 1.2)
                if not pirate.boss then
                    TweenService:Create(
                        label,
                        TweenInfo.new(
                            math.min(1.2, remaining),
                            Enum.EasingStyle.Linear,
                            Enum.EasingDirection.Out,
                            0,
                            false,
                            math.max(0, remaining - 1.2)
                        ),
                        { TextTransparency = 1 }
                    ):Play()
                end
                touch(map, "Pirate" .. pirate.user_id, 28, 28, x - 14, y - 14, 250, function()
                    if not dialog and (pirate.boss or os.clock() < scanExpires) then
                        request("gs_map_move", { map_x = pirate.map_x, map_y = pirate.map_y })
                    end
                end)
            end
        end
        local ownX, ownY = (world.x + 100) / 200 * w, (world.y + 100) / 200 * h
        mapMarker(map, world.safe and "map_raft_safe" or "map_raft", ownX, ownY)
        -- ARM MapView::updatePlayerInfo @ 0x4468d8 formats current BP as
        -- "%i %s". setPlayerPosition @ 0x448c64 places three lines to the
        -- marker's right (or flips to the left near the screen boundary).
        local bp = 0
        for _, raft in profile.data.rafts do
            if raft.state ~= 2 then
                bp += raft.current_bp
                for _, part in raft.components do
                    if part.state ~= 2 then
                        bp += part.current_bp
                    end
                end
            end
        end
        local font = resources.data.fonts.blue_highway or resources.data.fonts.rp_font_title
        local scaleText = 10 / math.max(1, font.height)
        local lines = {
            profile.data.display_name,
            tostring(bp) .. " BP",
            world.safe and "Safe Waters" or "Pirate Waters",
        }
        local contentWidth, lineHeight = 0, 0
        for _, line in lines do
            local tw, th = Hydra.BitmapFont.measure(font, line, 0, 0, scaleText, false, false)
            contentWidth = math.max(contentWidth, tw)
            lineHeight = math.max(lineHeight, th)
        end
        local pw = math.ceil(contentWidth) + 16
        local ph = math.ceil(lineHeight * 3) + 16
        local px = ownX + 15
        if px + pw > w then
            px = ownX - pw - 15
        end
        local py = ownY - 7.5
        px, py = math.clamp(px, 0, math.max(0, w - pw)), math.clamp(py, 0, math.max(0, h - ph))
        local ownMenu = frame(map, "RaftStatus", pw, ph, px, py, 260)
        local panelCell = resources:raw("gfx/menu/map_9slice.png")
        if not panelCell or resources:image(panelCell.image) == "" then
            panelCell = resources:raw("gfx/menu/popup_bg.png")
        end
        Hydra.NineSlice.new(
            ownMenu,
            resources,
            panelCell,
            { left = 8, right = 8, top = 8, bottom = 8 },
            pw,
            ph,
            260
        )
        for i, line in lines do
            local label = Hydra.BitmapFont.new(ownMenu, resources, font)
            label.root.Position = UDim2.fromOffset(8, 8 + (i - 1) * lineHeight)
            label.root.Size = UDim2.fromOffset(pw - 16, lineHeight)
            label:draw(
                line,
                pw - 16,
                lineHeight,
                scaleText,
                false,
                false,
                "LEFT",
                Color3.new(1, 1, 1),
                265,
                1,
                true
            )
        end
        touch(ownMenu, "StatusTouch", pw, ph, 0, 0, 270, function() end)
        touch(map, "OwnRaft", 28, 28, ownX - 14, ownY - 14, 255, function() end)
        if context then
            local bar =
                context:GetComponent("piratemapMenuTopElement/MapActionsIcon", "SpriteBarFG")
            if bar then
                bar("maskWidth"):SetFloat(109 * math.clamp(world.actions / 100, 0, 1))
            end
            local auto = context:GetComponent("piratemapMenuTopElement/AutoSafeWater", "Sprite")
            if auto then
                auto("spriteName"):SetString(
                    profile.data.auto_safe == 1 and "btn_autosafe_on" or "btn_autosafe_off"
                )
            end
            local quick = context:GetComponent("piratemapMenuTopElement/QuickTravel", "Sprite")
            if quick then
                quick("spriteName"):SetString(zoneIcons[world.zone] or "btn_quicktravel")
            end
            local count =
                context:GetComponent("piratemapMenuTopElement/MapActionsIcon", "TextMoveCount")
            if count then
                count("text"):SetString(tostring(world.actions))
            end
        end
    end
    local success, mounted = xpcall(function()
        local original = assert(
            resources:menu("menus/piratemap_menu.xml"),
            "Missing original piratemap_menu.xml"
        )
        local top = Menu.child(original, "piratemapMenuTopElement")
        local nodes = {}
        local spec = {
            { "Back", "btn_return" },
            {
                "AutoSafeWater",
                profile.data.auto_safe == 1 and "btn_autosafe_on" or "btn_autosafe_off",
            },
            { "QuickTravel", zoneIcons[profile.data.world.zone] or "btn_quicktravel" },
            { "PingSonar", "btn_sonar" },
        }
        for _, row in spec do
            local node = Menu.copy(Menu.child(top, row[1]))
            local cell = setArt(node, resources, "Sprite", row[2])
            local w, h = cell.ow or cell.w, cell.oh or cell.h
            Menu.setSize(node, w, h)
            local orient = Menu.tag(node, "orientation").attrs
            if row[1] == "AutoSafeWater" then
                orient.xOffset = "-3"
                orient.yOffset = "44"
            elseif row[1] == "Back" then
                local pos = Menu.tag(node, "position")
                if pos and pos.attrs.vAnchor == "TOP" then
                    orient.yOffset = "44"
                end
            elseif row[1] == "QuickTravel" then
                orient.xOffset = tostring(-w / 2 - 3)
                orient.yOffset = tostring(-h / 2 - 3)
            elseif row[1] == "PingSonar" then
                orient.xOffset = tostring(w / 2 + 3)
                orient.yOffset = tostring(-h / 2 - 3)
            end
            for _, c in node.children do
                if c.attrs.name == "IsNew" or c.attrs.name == "Text" then
                    c.props.visible = 0
                end
            end
            table.insert(nodes, node)
        end
        local moves = Menu.copy(Menu.child(top, "MapActionsIcon"))
        Menu.setSize(moves, 141, 50)
        local orient = Menu.tag(moves, "orientation").attrs
        orient.xOffset, orient.yOffset = "72", "-6"
        -- Bottom-left anchor belongs to the native moves meter; never
        -- position it below the screen.
        Menu.tag(moves, "position").attrs =
            { relativeTo = "SCREEN", hAnchor = "LEFT", vAnchor = "BOTTOM" }
        orient.hAnchor, orient.vAnchor = "LEFT", "BOTTOM"
        for _, row in
            {
                { "Sprite", "moves_raft" },
                { "SpriteBarBG", "moves_bar_empty" },
                { "SpriteBarFG", "moves_bar_full" },
                { "SpriteBarBallBG", "moves_cannonball" },
            }
        do
            local _, c = setArt(moves, resources, row[1], row[2])
            -- These cells already share the same original 141x50 offsets.
            c.children = {}
        end
        local count = Menu.child(moves, "TextMoveCount")
        count.children = {}
        count.props = {
            text = tostring(profile.data.world.actions),
            font = "blue_highway",
            pixelSize = 16,
            width = 65,
            height = 22,
            xOffset = 39,
            yOffset = 21,
            verticalCenter = 1,
            alignment = 1,
            visible = 1,
        }
        Menu.child(moves, "TextMoveTimer").props.visible = 0
        Menu.child(moves, "TextRegenLimit").props.visible = 0
        table.insert(nodes, moves)
        local definition = {
            children = {
                { tag = "element", attrs = { name = "piratemapMenuTopElement" }, children = nodes },
            },
        }
        return Hydra.MenuRedux.mount(root, resources, definition, {
            zOffset = 200,
            ["piratemapMenuTopElement/Back"] = close,
            ["piratemapMenuTopElement/AutoSafeWater"] = function()
                request("set_auto_safe_enabled", { is_enabled = profile.data.auto_safe ~= 1 })
            end,
            ["piratemapMenuTopElement/QuickTravel"] = quickTravel,
            ["piratemapMenuTopElement/PingSonar"] = function()
                request("ping_sonar", {})
            end,
        }, 640, 400)
    end, debug.traceback)
    if success then
        context = mounted
        modeButton = Widgets.button(root, "BattleMode", "", 204, 10, 232, 32, function()
            request("set_fleet_battle", { enabled = profile.data.world.fleet_battle ~= true })
        end)
        modeButton.ZIndex = 355
        modeButton.TextSize = 12
        modeButton.TextStrokeTransparency = 0.25
        modeArt = Hydra.Sprite.new(root, resources)
        local hint = Widgets.text(
            root,
            "BattleModeHint",
            "Only matching pirates appear on sonar",
            174,
            43,
            292,
            19,
            355
        )
        hint.TextSize = 11
        hint.TextStrokeTransparency = 0.2
        sonarCount = Instance.new("TextLabel")
        sonarCount.Name = "SonarCharges"
        sonarCount.Size = UDim2.fromOffset(34, 18)
        sonarCount.AnchorPoint = Vector2.new(0.5, 0.5)
        sonarCount.Position = UDim2.fromOffset(47, 384)
        sonarCount.BackgroundTransparency = 1
        sonarCount.TextColor3 = Color3.new(1, 1, 1)
        sonarCount.TextStrokeTransparency = 0.15
        sonarCount.Font = Enum.Font.GothamBold
        sonarCount.TextSize = 14
        sonarCount.ZIndex = 355
        sonarCount.Text = tostring(profile.data.materials["12"] or 0)
        sonarCount.Parent = root
        render()
        task.defer(function()
            if not closed then
                request("world_map", {})
            end
        end)
        task.spawn(function()
            while not closed do
                if scannedZone and not busy and not dialog and not profile.busy then
                    request("world_map", {})
                end
                task.wait(15)
            end
        end)
        local canvas = parent.Parent
        for _, attribute in { "ViewportWidth", "ViewportHeight" } do
            table.insert(
                viewportConnections,
                canvas:GetAttributeChangedSignal(attribute):Connect(function()
                    if not closed then
                        task.defer(render)
                    end
                end)
            )
        end
    else
        warn("Raft Pirates original map menu:", mounted)
        task.defer(close)
    end
    return { close = close }
end
return MapView
