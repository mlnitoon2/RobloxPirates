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

    local function close()
        if closed then
            return
        end
        closed = true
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
        body:ClearAllChildren()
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
        elseif tab == "Map" then
            local zones = catalogue.static.zones
            local mapPane = Widgets.frame(body, "Map", 140, 0, 390, 276, nil, 215)
            local selected = data.world.zone
            local function render()
                mapPane:ClearAllChildren()
                local zone = catalogue.zones[selected]
                if not zone then
                    return
                end
                local key = zone.mapfile:match("([^/]+)%.tmx$")
                local mapData = (resources.data.maps or {})[key]
                if mapData then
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
                        local w = profile.data.world
                        Widgets.text(
                            map,
                            "Marker",
                            "●",
                            (w.x + 100) / 200 * mapData.width * mapData.tileWidth * scale - 9,
                            (w.y + 100) / 200 * mapData.height * mapData.tileHeight * scale - 9,
                            18,
                            18,
                            252
                        )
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
            Widgets.button(body, "Travel", "Travel", 500, 235, 130, 40, function()
                request("zone_goto", { zoneid = selected }, "Map")
            end)
            Widgets.button(body, "Sonar", "Sonar", 500, 186, 130, 40, function()
                request("ping_sonar", {}, "Map")
            end)
            render()
        elseif tab == "Quests" then
            local q = catalogue.static.quests[data.quest_index + 1]
            if q then
                Widgets.text(body, "Quest", q.name, 30, 15, 580, 36, 240)
                local label =
                    Widgets.text(body, "Description", q.description, 40, 55, 560, 120, 240)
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
    Widgets.button(frame, "Close", "Back", 516, 350, 112, 38, close)
    show(kind)
    return { close = close }
end
return PanelView
