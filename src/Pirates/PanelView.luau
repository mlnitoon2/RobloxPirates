local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)
local Widgets = require(script.Parent.Widgets)
local PanelView = {}

function PanelView.open(parent, resources, kind, profile, catalogue, onClose, onSelect)
    local frame = Widgets.frame(parent, kind, 0, 0, 640, 400, Color3.fromRGB(16, 43, 62), 200)
    local body = Widgets.frame(frame, "Content", 0, 45, 640, 285, nil, 201)
    local status = Widgets.text(frame, "Status", "", 12, 325, 616, 20, 245)
    local heading = Widgets.text(frame, "Heading", "", 0, 8, 640, 34, 240)
    heading.TextSize = 20
    local closed = false
    local sonarResults = {}
    local discoveryOpen = false
    local discoveryRow
    local mapAnimations = {}
    local function clearAnimations()
        for _, anim in mapAnimations do
            anim:destroy()
        end
        table.clear(mapAnimations)
    end
    local function animatedMarker(parentFrame, name, x, y, maxSize)
        local group = (resources.data.animations or {})["xml_bin/anim_map_raft.bin"]
        local comp = group and group[name]
        if not comp or not comp.width or not comp.height then
            return false
        end
        local anim = Hydra.AEAnim.new(parentFrame, resources, comp, group)
        anim.scale = math.min(1, maxSize / math.max(1, comp.width, comp.height))
        anim.origin = Vector2.new(x - comp.width * anim.scale / 2, y - comp.height * anim.scale / 2)
        anim.z = 253
        anim:seek(0)
        local visible = false
        for _, sprite in anim.sprites do
            visible = visible or sprite.gui.Visible
        end
        if not visible then
            anim:destroy()
            return false
        end
        anim:play(true)
        table.insert(mapAnimations, anim)
        return true
    end

    local function close()
        if closed then
            return
        end
        closed = true
        clearAnimations()
        frame:Destroy()
        onClose()
    end
    local function list(count, height)
        local scroll = Instance.new("ScrollingFrame")
        scroll.Name = "Items"
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.Size = UDim2.fromOffset(600, 280)
        scroll.Position = UDim2.fromOffset(20, 0)
        scroll.CanvasSize = UDim2.fromOffset(0, count * height)
        scroll.ScrollBarThickness = 5
        scroll.Parent = body
        scroll.ZIndex = 210
        return scroll
    end
    local show
    local function request(command, params, tab)
        if closed then
            return
        end
        local ok, message, result = profile:request(command, params)
        if closed then
            return
        end
        if ok then
            if command == "ping_sonar" then
                sonarResults = result and result.infos or {}
            end
            show(tab)
            status.Text = "Success"
        else
            status.Text = message
        end
    end
    show = function(tab)
        if closed then
            return
        end
        clearAnimations()
        body:ClearAllChildren()
        discoveryOpen = tab == "Discovery"
        heading.Text = string.upper(tab)
        local data = profile.data
        if not data then
            return
        end
        status.Text = "Gold: "
            .. tostring(data.materials["4"] or 0)
            .. "   |   Zone: "
            .. data.world.zone
        if tab == "Shop" then
            local rows = catalogue.static.store_items
            local scroll = list(#rows, 56)
            for i, row in ipairs(rows) do
                local block = Widgets.frame(
                    scroll,
                    "Item" .. i,
                    0,
                    (i - 1) * 56,
                    580,
                    52,
                    Color3.fromRGB(35, 61, 80),
                    220
                )
                Widgets.text(block, "Item", row.item_title, 65, 0, 290, 24, 240)
                local currency = catalogue.materials[row.currency_id]
                Widgets.text(
                    block,
                    "Price",
                    tostring(row.price) .. " " .. (currency and currency.name or "currency"),
                    65,
                    24,
                    290,
                    24,
                    240
                )
                local cell = resources:cell("xml_resources/" .. row.sheet_id, row.image_id)
                if cell and cell.w > 0 then
                    local sprite = Hydra.Sprite.new(block, resources)
                    if sprite:setCell(cell) then
                        local scale = math.min(48 / (cell.ow or cell.w), 48 / (cell.oh or cell.h))
                        sprite:pose(8, 2, scale, scale, 0, 1, 240)
                    end
                end
                local caption = row.currency_id == 11 and "Unavailable" or "Buy"
                local button = Widgets.button(block, "Buy", caption, 450, 6, 115, 38, function()
                    request("purchase_item", { itemname = row.item_name }, "Shop")
                end)
                if row.currency_id == 11 then
                    button.Active = false
                    button.Interactable = false
                end
            end
        elseif tab == "Inventory" then
            local materials = catalogue.static.materials
            local scroll = list(#materials, 30)
            for i, row in ipairs(materials) do
                Widgets.text(
                    scroll,
                    "Material" .. i,
                    row.name .. "  ×  " .. tostring(data.materials[tostring(row.material_id)] or 0),
                    0,
                    (i - 1) * 30,
                    580,
                    28,
                    240
                )
            end
        elseif tab == "Blueprints" then
            local owned = catalogue:owned(data)
            local scroll = list(#owned, 54)
            for i, bp in ipairs(owned) do
                local def = catalogue.objects[bp.object_id]
                Widgets.text(scroll, "Blueprint", bp.name, 0, (i - 1) * 54, 350, 48, 240)
                Widgets.button(scroll, "Build", "Build", 450, (i - 1) * 54 + 5, 115, 38, function()
                    onSelect(def)
                    close()
                end)
            end
        elseif tab == "Discovery" and discoveryRow then
            heading.Text = discoveryRow.name
            local group = (resources.data.animations or {})["xml_bin/anim_location_barnacle_bill.bin"]
            local comp = group and (group.idle or group.Idle)
            if comp then
                local anim = Hydra.AEAnim.new(body, resources, comp, group)
                anim.scale = math.min(1, 340 / math.max(1, comp.width))
                anim.origin = Vector2.new(
                    320 - comp.width * anim.scale / 2,
                    135 - comp.height * anim.scale / 2
                )
                anim.z = 235
                anim:seek(0)
                local visible = false
                for _, sprite in anim.sprites do
                    visible = visible or sprite.gui.Visible
                end
                if visible then
                    anim:play(true)
                    table.insert(mapAnimations, anim)
                else
                    anim:destroy()
                    Widgets.text(body, "DiscoveryName", discoveryRow.name, 30, 60, 580, 50, 240)
                end
            else
                Widgets.text(body, "DiscoveryName", discoveryRow.name, 30, 60, 580, 50, 240)
            end
            Widgets.button(body, "LeaveDiscovery", "Leave discovery", 220, 235, 200, 40, function()
                show("Map")
            end)
        elseif tab == "Map" then
            local zones = catalogue.static.zones
            local mapPane = Widgets.frame(body, "Map", 140, 0, 390, 276, nil, 215)
            local selected = data.world.zone
            local function render()
                clearAnimations()
                mapPane:ClearAllChildren()
                local zone = catalogue.zones[selected]
                if not zone then
                    return
                end
                local key = zone.mapfile:match("([^/]+)%.tmx$")
                local mapData = (resources.data.maps or {})[key]
                if mapData then
                    mapData = table.clone(mapData)
                    mapData.bakedImage = "gfx/map/flattened/" .. key .. ".png"
                    local scale = math.min(
                        390 / (mapData.width * mapData.tileWidth),
                        260 / (mapData.height * mapData.tileHeight)
                    )
                    local map = Hydra.TileMap.mount(mapPane, resources, mapData, scale)
                    local marker = Widgets.button(
                        mapPane,
                        "MapClick",
                        "",
                        0,
                        0,
                        mapData.width * mapData.tileWidth * scale,
                        mapData.height * mapData.tileHeight * scale,
                        function() end
                    )
                    marker.BackgroundTransparency = 1
                    marker.InputBegan:Connect(function(input)
                        if selected ~= profile.data.world.zone then
                            return
                        end
                        if
                            input.UserInputType ~= Enum.UserInputType.MouseButton1
                            and input.UserInputType ~= Enum.UserInputType.Touch
                        then
                            return
                        end
                        local relative = Vector2.new(input.Position.X, input.Position.Y)
                            - marker.AbsolutePosition
                        local x = math.clamp(
                            math.round(relative.X / marker.AbsoluteSize.X * 200 - 100),
                            -95,
                            95
                        )
                        local y = math.clamp(
                            math.round(relative.Y / marker.AbsoluteSize.Y * 200 - 100),
                            -95,
                            95
                        )
                        request("gs_map_move", { map_x = x, map_y = y }, "Map")
                    end)
                    if selected == profile.data.world.zone then
                        for _, pirate in sonarResults do
                            if pirate.zone == selected then
                                local markerX = (pirate.map_x + 100)
                                    / 200
                                    * mapData.width
                                    * mapData.tileWidth
                                    * scale
                                local markerY = (pirate.map_y + 100)
                                    / 200
                                    * mapData.height
                                    * mapData.tileHeight
                                    * scale
                                if
                                    not animatedMarker(
                                        map,
                                        pirate.safe == 1 and "map_raft_sonar_safe"
                                            or "map_raft_sonar",
                                        markerX,
                                        markerY,
                                        22
                                    )
                                then
                                    local icon = Widgets.text(
                                        map,
                                        "NearbyPirate",
                                        pirate.safe == 1 and "○" or "◆",
                                        markerX - 8,
                                        markerY - 8,
                                        16,
                                        16,
                                        253
                                    )
                                    icon.TextColor3 = Color3.fromRGB(255, 140, 80)
                                end
                            end
                        end
                        local w = profile.data.world
                        local markerX = (w.x + 100)
                            / 200
                            * mapData.width
                            * mapData.tileWidth
                            * scale
                        local markerY = (w.y + 100)
                            / 200
                            * mapData.height
                            * mapData.tileHeight
                            * scale
                        if
                            not animatedMarker(
                                map,
                                w.safe and "map_raft_safe" or "map_raft",
                                markerX,
                                markerY,
                                24
                            )
                        then
                            Widgets.text(
                                map,
                                "Marker",
                                "●",
                                markerX - 9,
                                markerY - 9,
                                18,
                                18,
                                252
                            )
                        end
                    end
                else
                    Widgets.text(mapPane, "Missing", "Map assets unavailable", 0, 80, 390, 40, 240)
                end
                status.Text = (zone.display_name or zone.name)
                    .. "  |  Moves: "
                    .. profile.data.world.actions
            end
            for i, zone in ipairs(zones) do
                Widgets.button(
                    body,
                    "Zone" .. i,
                    zone.display_name or zone.name,
                    8,
                    (i - 1) * 48,
                    128,
                    42,
                    function()
                        selected = zone.id
                        render()
                    end
                ).TextSize =
                    11
            end
            Widgets.button(
                body,
                "AutoSafe",
                data.auto_safe == 1 and "Auto-safe: On" or "Auto-safe: Off",
                500,
                88,
                130,
                40,
                function()
                    request(
                        "set_auto_safe_enabled",
                        { is_enabled = profile.data.auto_safe ~= 1 },
                        "Map"
                    )
                end
            )
            Widgets.button(body, "Travel", "Travel", 500, 235, 130, 40, function()
                request("zone_goto", { zoneid = selected }, "Map")
            end)
            Widgets.button(body, "Sonar", "Sonar", 500, 186, 130, 40, function()
                request("ping_sonar", {}, "Map")
            end)
            local discoveries = {}
            for _, row in catalogue.static.discoveries do
                if row.zoneLocation == data.world.zone then
                    table.insert(discoveries, row)
                end
            end
            if #discoveries > 0 then
                Widgets.button(body, "Discoveries", "Discoveries", 500, 137, 130, 40, function()
                    show("Discoveries")
                end)
            end
            render()
        elseif tab == "Discoveries" then
            local rows = {}
            for _, row in catalogue.static.discoveries do
                if row.zoneLocation == data.world.zone then
                    table.insert(rows, row)
                end
            end
            local scroll = list(#rows, 52)
            for index, row in rows do
                local visited = table.find(data.discoveries, row.id) ~= nil
                Widgets.text(
                    scroll,
                    "Discovery",
                    row.name .. (visited and " • Visited" or ""),
                    0,
                    (index - 1) * 52,
                    420,
                    48,
                    240
                )
                Widgets.button(
                    scroll,
                    "Visit",
                    "Visit",
                    440,
                    (index - 1) * 52 + 4,
                    130,
                    40,
                    function()
                        if closed or profile.busy then
                            return
                        end
                        local ok, message =
                            profile:request("discovery_goto", { discoveryid = row.id })
                        if closed then
                            return
                        end
                        if ok then
                            discoveryRow = row
                            show("Discovery")
                        else
                            status.Text = message
                        end
                    end
                )
            end
        elseif tab == "Quests" then
            local q = catalogue.static.quests[data.quest_index + 1]
            if q then
                Widgets.text(body, "Quest", q.name, 30, 15, 580, 36, 240)
                local cell = resources:cell(q.sheet_id, q.image_id)
                local descriptionX, descriptionWidth = 40, 560
                if cell and resources:image(cell.image) ~= "" then
                    local sprite = Hydra.Sprite.new(body, resources)
                    sprite:setCell(cell)
                    local scale = math.min(
                        150 / math.max(1, cell.ow or cell.w),
                        120 / math.max(1, cell.oh or cell.h)
                    )
                    sprite:pose(30, 55, scale, scale, 0, 1, 240)
                    descriptionX, descriptionWidth = 200, 400
                end
                local label = Widgets.text(
                    body,
                    "Description",
                    q.description,
                    descriptionX,
                    55,
                    descriptionWidth,
                    120,
                    240
                )
                label.TextWrapped = true
                Widgets.button(body, "Read", "Read", 230, 190, 180, 40, function()
                    request("gs_quest_read", { quest_id = q.id }, "Quests")
                end)
            else
                Widgets.text(body, "Complete", "Tutorial complete", 0, 75, 640, 35, 240)
            end
        end
    end
    for i, name in ipairs({ "Shop", "Inventory", "Blueprints", "Map", "Quests" }) do
        Widgets.button(frame, name, name, 8 + (i - 1) * 98, 350, 94, 38, function()
            show(name)
        end)
    end
    Widgets.button(frame, "Close", "Back", 516, 350, 112, 38, function()
        if discoveryOpen then
            show("Map")
        else
            close()
        end
    end)
    show(kind)
    return { close = close }
end
return PanelView
