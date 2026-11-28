local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)
local Widgets = require(script.Parent.Widgets)
local Menu = require(script.Parent.OriginalMenu)
local Hud = {}
local sheet = "xml_resources/rp_menu.xml"

function Hud.button(parent, resources, name, spriteName, caption, x, y, w, h, callback)
    local button = Widgets.button(parent, name, caption, x, y, w, h, callback)
    local cell = resources:cell(sheet, spriteName)
    if cell and resources:image(cell.image) ~= "" then
        local sprite = Hydra.Sprite.new(parent, resources)
        sprite:setCell(cell)
        local scale = math.min(w / (cell.ow or cell.w), h / (cell.oh or cell.h))
        sprite:pose(
            x + (w - (cell.ow or cell.w) * scale) / 2,
            y + (h - (cell.oh or cell.h) * scale) / 2,
            scale,
            scale,
            0,
            1,
            248
        )
        button.BackgroundTransparency = 1
        button.TextTransparency = 1
        button.ZIndex = 249
        sprite.gui.Active = false
    end
    return button
end

local function namedChild(node, name)
    for _, child in node.children or {} do
        if child.attrs and child.attrs.name == name then
            return child
        end
    end
end

local function component(context, name, componentName)
    return context:GetComponent("topElement/NormalHud/" .. name, componentName)
end

local function setVisible(context, name, componentName, visible)
    local object = component(context, name, componentName)
    if object then
        object("visible"):SetInt(visible and 1 or 0)
    end
end

function Hud.mount(parent, resources, actions)
    local root = Widgets.frame(parent, "OriginalHud", 0, 0, 640, 400, nil, 120)
    local definition = resources:menu("menus/hud.xml")
    local topElement = definition and namedChild(definition, "topElement")
    local normalHud = topElement and namedChild(topElement, "NormalHud")
    local context
    local bus = Hydra.MessageBus.new()
    local normalNames =
        { "QuestMenu", "MainMenu", "PirateMap", "EventNotification", "SafeFlag", "DaringMeter" }
    local buttons = {
        QuestMenu = "Sprite",
        MainMenu = "Sprite",
        PirateMap = "Sprite",
        EventNotification = "ViewToggleSprite",
    }
    local fallbackSafety
    local fallbackDaring

    if normalHud and resources:image("gfx/menu/rp_menu.png") ~= "" then
        -- Use the original XML elements themselves, including their component
        -- definitions, anchors, initializers, and stored scripts. Other HUD
        -- modes have separate controllers until their native APIs are ported.
        local nodes = {}
        for _, name in normalNames do
            local node = namedChild(normalHud, name)
            if node then
                if name == "DaringMeter" and resources.data.templates.DaringMeterTemplate then
                    -- The original atlas parts share a 138x74 canvas.
                    node = Menu.copy(node)
                    Menu.expand(node, resources.data.templates.DaringMeterTemplate)
                    Menu.setSize(node, 138, 74)
                    local orient = Menu.tag(node, "orientation")
                    orient.attrs.yOffset = "44"
                    local icons = {
                        Sprite = "menu_daring_bg",
                        Fill = "menu_daring_fill",
                        OpenChest = "menu_daring_open",
                        ClosedChest = "menu_daring_closed",
                        Lock = "menu_daring_lock",
                    }
                    local keep = {}
                    for _, c in node.children do
                        local n = c.attrs.name
                        if icons[n] then
                            c.children = {
                                {
                                    tag = "position",
                                    attrs = {
                                        relativeTo = "PARENT",
                                        hAnchor = "LEFT",
                                        vAnchor = "TOP",
                                    },
                                },
                                {
                                    tag = "orientation",
                                    attrs = {
                                        hAnchor = "LEFT",
                                        vAnchor = "TOP",
                                        priority = n == "Sprite" and "0"
                                            or n == "Fill" and "-1"
                                            or "-2",
                                    },
                                },
                            }
                            c.props = {
                                sheetName = sheet,
                                spriteName = icons[n],
                                width = 138,
                                height = 74,
                                visible = (n == "Sprite" or n == "Fill") and 1 or 0,
                            }
                            table.insert(keep, c)
                        elseif n == "TextDisplayLevel" or n == "TextDisplay" then
                            c.children = {}
                            c.props = {
                                font = "rp_font_title",
                                text = "",
                                width = 75,
                                height = 17,
                                size = 0.55,
                                xOffset = 25,
                                yOffset = n == "TextDisplayLevel" and 6 or 24,
                                alignment = 1,
                                visible = 1,
                            }
                            table.insert(keep, c)
                        elseif n == "Touch" then
                            c.children = {}
                            c.props = { width = 138, height = 74, enabled = 1 }
                            table.insert(keep, c)
                        elseif c.tag == "size" or c.tag == "position" or c.tag == "orientation" then
                            table.insert(keep, c)
                        end
                    end
                    node.children = keep
                end
                table.insert(nodes, node)
            end
        end
        local rootNodes = { { tag = "element", attrs = { name = "NormalHud" }, children = nodes } }
        local arrow = namedChild(topElement, "TutorialArrow")
        if arrow then
            table.insert(rootNodes, arrow)
        end
        local projectedDefinition = {
            children = {
                { tag = "element", attrs = { name = "topElement" }, children = rootNodes },
            },
        }

        local bindings = {
            bus = bus,
            zOffset = 120,
            menuName = "MenuReduxElement_Root",
            environment = {
                game = {
                    engineReceiver = function()
                        return bus
                    end,
                    MsgCheckForNewDailyQuest = function()
                        return { name = "rp::MsgCheckForNewDailyQuest" }
                    end,
                },
            },
        }

        for name in buttons do
            bindings["topElement/NormalHud/" .. name] = function()
                if actions[name] then
                    actions[name]()
                end
            end
        end
        bindings["topElement/NormalHud/SafeFlag"] = function()
            if actions.SafeFlag then
                actions.SafeFlag()
            end
        end
        bindings["topElement/NormalHud/DaringMeter"] = function()
            if actions.DaringMeter then
                actions.DaringMeter()
            end
        end

        local success, mounted =
            pcall(Hydra.MenuRedux.mount, root, resources, projectedDefinition, bindings, 640, 400)
        if success then
            context = mounted
            local usable = true
            for name, spriteName in buttons do
                local sprite = component(context, name, spriteName)
                local touch = component(context, name, "Touch")
                if not sprite or not touch or sprite("width"):GetInt() <= 0 then
                    usable = false
                    break
                end
                sprite("visible"):SetInt(1)
                touch("enabled"):SetInt(1)
            end
            if not usable then
                context:destroy()
                context = nil
            end
        else
            warn("Raft Pirates HUD:", mounted)
            root:ClearAllChildren()
        end
    end

    if not context then
        Hud.button(
            root,
            resources,
            "QuestMenu",
            "btn_challenges",
            "Quests",
            0,
            0,
            64,
            48,
            actions.QuestMenu
        )
        Hud.button(
            root,
            resources,
            "MainMenu",
            "btn_mainmenu",
            "Shop",
            -3,
            349,
            64,
            48,
            actions.MainMenu
        )
        Hud.button(
            root,
            resources,
            "PirateMap",
            "btn_quicktravel",
            "Map",
            579,
            354,
            64,
            49,
            actions.PirateMap
        )
        Hud.button(
            root,
            resources,
            "EventNotification",
            "btn_toggle",
            "Grid",
            492,
            0,
            64,
            48,
            actions.EventNotification
        )
        fallbackSafety = Widgets.text(root, "Safety", "", 85, 0, 140, 30, 243)
        fallbackDaring = Hud.button(
            root,
            resources,
            "DaringMeter",
            "daring_meter",
            "Daring",
            558,
            0,
            75,
            45,
            actions.DaringMeter
        )
    else
        setVisible(context, "EventNotification", "Sprite", false)
        -- Native onPostInit places centered corner icons fully inside the screen.
        for _, entry in { { "QuestMenu", 1, 1 }, { "MainMenu", 1, -1 }, { "PirateMap", -1, -1 } } do
            local name, sx, sy = table.unpack(entry)
            local object = context:GetElement("topElement/NormalHud/" .. name)
            local sprite = component(context, name, "Sprite")
            if object and sprite and name ~= "PirateMap" then
                object("xOffset"):SetFloat(
                    sx * sprite("width"):GetFloat() / 2 - (sy < 0 and 3 or 0)
                )
                object("yOffset"):SetFloat(
                    sy * sprite("height"):GetFloat() / 2
                        - (sy < 0 and 3 or 0)
                        + (sy > 0 and 44 or 0)
                )
            elseif object and sprite then
                object("xOffset"):SetFloat(-3)
                object("yOffset"):SetFloat(-3)
            end
        end
        for _, name in { "SafeFlag", "DaringMeter", "EventNotification" } do
            local obj = context:GetElement("topElement/NormalHud/" .. name)
            if obj then
                obj("yOffset"):SetFloat(44)
            end
        end
        context:solve()
        local normal = context:GetElement("topElement/NormalHud")
        if normal then
            normal("enabled"):SetInt(1)
        end
    end

    -- The options assets referenced by options.xml are absent from the APK.
    -- Use an available original sound icon to open the adapted settings panel.
    if actions.Admin then
        Hud.button(root, resources, "Admin", "btn_mainmenu", "", 582, 105, 52, 48, actions.Admin).ZIndex =
            500
    end
    if actions.Settings then
        local hit = Hud.button(
            root,
            resources,
            "Settings",
            "rp_sound_on",
            "Settings",
            582,
            47,
            52,
            48,
            actions.Settings
        )
        hit.ZIndex = 510
        hit.Active = true
        hit.Selectable = true
        hit.AutoButtonColor = false
    end
    local currentQuest
    local function update(profile, quest)
        currentQuest = quest
        if not profile then
            return
        end
        if fallbackSafety then
            fallbackSafety.Text = profile.world.safe and "Safe water" or "Open water"
        end
        if fallbackDaring then
            fallbackDaring.Text = "Daring " .. tostring(profile.daring_level or 0)
            fallbackDaring.Interactable = (profile.daring_finish or 0) <= os.time()
        end
        if not context then
            return
        end

        local normal = context:GetElement("topElement/NormalHud")
        if normal then
            normal("safeWater"):SetInt(profile.world.safe and 1 or 0)
        end
        setVisible(context, "SafeFlag", "Sprite", profile.world.safe)
        local meter = context:GetElement("topElement/NormalHud/DaringMeter")
        if meter then
            local ready = not profile.world.safe
                and profile.daring_paused ~= true
                and (profile.daring_finish or 0) <= os.time()
                and (profile.daring_level or 0) < 100
            for _, name in { "DaringExplosion", "OpenChestGlow", "UsingLiquidCourage", "Lock" } do
                setVisible(context, "DaringMeter", name, false)
            end
            setVisible(context, "DaringMeter", "OpenChest", ready)
            setVisible(context, "DaringMeter", "ClosedChest", not ready)
            setVisible(
                context,
                "DaringMeter",
                "Lock",
                profile.world.safe or profile.daring_paused == true
            )
            local fill = component(context, "DaringMeter", "Fill")
            if fill then
                local remaining = math.max(0, (profile.daring_finish or 0) - os.time())
                fill("maskWidth"):SetFloat(
                    8
                        + 100
                            * ((profile.world.safe or profile.daring_paused == true) and 0 or (ready and 1 or math.clamp(
                                1 - remaining / 60,
                                0,
                                1
                            )))
                )
            end
            local level = component(context, "DaringMeter", "TextDisplayLevel")
            if level then
                level("text"):SetString(tostring(profile.daring_level or 0))
                level("width"):SetInt(72)
                level("height"):SetInt(16)
                level("visible"):SetInt(1)
            end
        end
        setVisible(
            context,
            "QuestMenu",
            "IsNew",
            profile.quest_unread == true and quest ~= nil and quest.quest_type_id == 1
        )

        local safeTouch = component(context, "SafeFlag", "Touch")
        if safeTouch then
            safeTouch("enabled"):SetInt(profile.world.safe and 1 or 0)
        end

        local targetNames = {
            challenge_charter = "QuestMenu",
            main_menu_map = "PirateMap",
            main_menu_rafts = "MainMenu",
            main_menu_weapons = "MainMenu",
            toggle_button = "EventNotification",
        }
        local targetName = quest and targetNames[quest.highlight_feature]
        local target = targetName and component(context, targetName, buttons[targetName])
        local arrow = context:GetComponent("topElement/TutorialArrow", "Sprite")
        local arrowElement = context:GetElement("topElement/TutorialArrow")
        if arrow and arrowElement then
            arrow("visible"):SetInt(target and 1 or 0)
            if target then
                local isBottom = targetName == "MainMenu" or targetName == "PirateMap"
                arrow("rotation"):SetFloat(isBottom and math.pi or 0)
                arrowElement("xOffset"):SetInt(
                    target("absX"):GetInt() + target("width"):GetInt() / 2
                )
                arrowElement("yOffset"):SetInt(
                    target("absY"):GetInt() + (isBottom and -12 or target("height"):GetInt() + 12)
                )
                context:solve()
            end
        end
        bus:Send({ name = "rp::MsgOceanSafetyUpdate", isSafe = profile.world.safe and 1 or 0 })
    end

    return {
        root = root,
        native = context ~= nil,
        update = update,
        tick = function(profile)
            if profile then
                update(profile, currentQuest)
            end
        end,
        destroy = function()
            if context then
                context:destroy()
            end
            root:Destroy()
        end,
    }
end

return Hud
