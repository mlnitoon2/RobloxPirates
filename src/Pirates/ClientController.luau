local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Hydra = require(ReplicatedStorage:WaitForChild("Hydra"))
local Pirates = ReplicatedStorage:WaitForChild("Pirates")
local OceanView = require(Pirates.OceanView)
local Widgets = require(Pirates.Widgets)
local DiveView = require(Pirates.DiveView)
local RewardsView = require(Pirates.RewardsView)
local FleetView = require(Pirates.FleetView)
local Catalogue = require(Pirates.Catalogue)
local ProfileClient = require(Pirates.ProfileClient)
local PanelView = require(Pirates.PanelView)
local QuestView = require(Pirates.QuestView)
local MapView = require(Pirates.MapView)
local SettingsView = require(Pirates.SettingsView)
local AdminView = require(Pirates.AdminView)
local DaringView = require(Pirates.DaringView)
local Hud = require(Pirates.Hud)
local GameClient = require(Pirates.GameClient)
local BattleView = require(Pirates.BattleView)
local BattleLobby = require(Pirates.BattleLobby)
local TitleView = require(Pirates.TitleView)
local StoreView = require(Pirates.StoreView)
local PlacementPreview = require(Pirates.PlacementPreview)
local ObjectSelectionView = require(Pirates.ObjectSelectionView)

local StaticData = require(ReplicatedStorage.StaticData)
local Generated = require(ReplicatedStorage.Generated)
local AssetIds = require(ReplicatedStorage.AssetIds)

local NativeGeometry = require(script.Parent.NativeGeometry)
local ClientController = {}

function ClientController.start(ownerScript: LocalScript)
    local gameClient = GameClient.new()
    local playerProfile = ProfileClient.new()
    local catalogue = Catalogue.new(StaticData)
    local ids = AssetIds
    if AssetIds["gfx/menu/rp_diving_clean.png"] then
        ids = table.clone(AssetIds)
        ids["gfx/menu/rp_diving.png"] = AssetIds["gfx/menu/rp_diving_clean.png"]
    end
    local resources = Hydra.Resources.new(Generated, ids)
    local audio = Hydra.SoundEngine.new(resources)
    local function applySettings(data)
        local settings = data and data.settings or {}
        Hydra.SoundEngine.setChannelVolume("Music", (settings.music or 100) / 100)
        Hydra.SoundEngine.setChannelVolume("SFX", (settings.sfx or 100) / 100)
    end
    local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
    local canvas = Hydra.Canvas.new(playerGui, 640, 400)
    if UserInputService.TouchEnabled then
        playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
    end
    -- Keep UI audio owned by the session, not by the button or popup that closes.
    local lastClick = 0
    local function bindClick(node)
        if node:IsA("GuiButton") then
            node.Activated:Connect(function()
                if os.clock() - lastClick > 0.08 then
                    lastClick = os.clock()
                    audio:play("audio/sfx/menu_button_down.wav")
                end
            end)
        end
    end
    local clickConnection = canvas.gui.DescendantAdded:Connect(bindClick)
    pcall(function()
        StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
    end)
    pcall(function()
        StarterGui:SetCore("TopbarEnabled", false)
    end)
    local root = canvas.root
    local ocean = OceanView.new(12)

    -- Scene references
    local scene
    local titleMenu
    local titleFleet
    local hud
    local board
    local fleet
    local placementPreview
    local statusLabel
    local modeButton
    local cancelBuild
    local confirmBuild
    local placementWorld
    local updatePlacement
    local commitPlacement

    -- Active overlays
    local overlay
    local dive
    local battleOverlay
    local openPanel
    local shownQuest
    local startDive
    local openBattle
    local showTitle

    -- Build and input state
    local buildMode = "Select"
    local selectedDefinition
    local selectedComponent
    local showGrid = false
    local dragGesture
    local needsRedraw = false

    local function syncBuildButtons()
        local available = fleet ~= nil and not overlay and not dive and not battleOverlay
        local placing = (buildMode == "Build" and selectedDefinition ~= nil)
            or (buildMode == "Move" and selectedComponent ~= nil)
        if confirmBuild and confirmBuild.Parent then
            confirmBuild.Visible = available and placing
        end
        if cancelBuild and cancelBuild.Parent then
            cancelBuild.Visible = available and buildMode ~= "Select"
        end
    end

    local function draw()
        syncBuildButtons()
        if not fleet or not playerProfile.data then
            return
        end
        local placing = buildMode == "Build" or (buildMode == "Move" and selectedComponent ~= nil)
        local battlePoints = fleet:draw(ocean, showGrid or placing, placing)
        if placing and updatePlacement then
            updatePlacement()
        elseif placementPreview then
            placementPreview:hide()
        end
        if hud then
            hud.update(
                playerProfile.data,
                catalogue.static.quests[playerProfile.data.quest_index + 1]
            )
        end
        -- Keep diagnostics in the Output rather than over the native HUD.
        statusLabel.Text = string.format(
            "BP %d  |  Gold %d  |  %s",
            battlePoints,
            playerProfile.data.materials["4"] or 0,
            buildMode == "Build"
                    and (selectedDefinition and selectedDefinition.name or "Select blueprint")
                or buildMode
        )
    end

    local function clear()
        if titleMenu then
            titleMenu.destroy()
            titleMenu = nil
        end
        if titleFleet then
            titleFleet:destroy()
            titleFleet = nil
        end
        if hud then
            hud.destroy()
            hud = nil
        end
        if placementPreview then
            placementPreview:destroy()
            placementPreview = nil
        end
        if fleet then
            fleet:destroy()
            fleet = nil
        end
        if scene then
            scene:Destroy()
        end
        canvas:setModalDim(false)
        cancelBuild = nil
        confirmBuild = nil
        scene = Widgets.frame(root, "Scene", 0, 0, 640, 400, nil, 1)
        canvas.backdrop.BackgroundColor3 = Color3.fromRGB(8, 32, 53)
        local oldGradient = canvas.backdrop:FindFirstChildOfClass("UIGradient")
        if oldGradient then
            oldGradient:Destroy()
        end
        board = nil
        dragGesture = nil
    end

    local function hideScene(keepOcean: boolean?)
        canvas:setModalDim(keepOcean == true)
        if placementPreview then
            placementPreview:hide()
        end
        local hidden = {}
        for _, child in ipairs(scene:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible and not (keepOcean and child == board) then
                child.Visible = false
                table.insert(hidden, child)
            end
        end
        return function()
            canvas:setModalDim(false)
            for _, child in ipairs(hidden) do
                if child.Parent then
                    child.Visible = true
                end
            end
            needsRedraw = true
            syncBuildButtons()
        end
    end

    local function request(command, parameters)
        local success, message, result = playerProfile:request(command, parameters)
        if success and command ~= "gs_settings" then
            audio:play("audio/sfx/menu_button_down.wav")
        end
        if message and message ~= "" and statusLabel then
            statusLabel.Text = message
            if not success then
                warn("Raft Pirates:", message)
            end
        end
        return success, result
    end

    local function oceanBackground()
        scene.BackgroundTransparency = 1
        canvas.backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
        local gradient = Instance.new("UIGradient")
        gradient.Color =
            ColorSequence.new(Color3.fromRGB(83, 183, 172), Color3.fromRGB(56, 144, 134))
        gradient.Rotation = 90
        scene.BackgroundTransparency = 1
        local oldGradient = canvas.backdrop:FindFirstChildOfClass("UIGradient")
        if oldGradient then
            oldGradient:Destroy()
        end
        canvas.backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
        gradient.Parent = canvas.backdrop
    end
    local function showOcean()
        clear()
        oceanBackground()
        applySettings(playerProfile.data)
        audio:playMP3("audio/music/ambient.mp3")
        board = Widgets.frame(scene, "Ocean", 0, 0, 640, 400, nil, 2)
        fleet = FleetView.new(board, resources, catalogue)
        placementPreview = PlacementPreview.new(board, resources)
        placementWorld = nil
        local function placementDefinition()
            if buildMode == "Build" then
                return selectedDefinition, nil
            end
            if buildMode == "Move" and selectedComponent then
                local raft = fleet.rafts[selectedComponent.parent]
                local part = raft and raft.components[selectedComponent.id]
                if part then
                    local def = table.clone(part.definition)
                    def.flipped = part.flipped
                    return def, part.id
                end
            end
        end
        updatePlacement = function(point)
            local def, ignore = placementDefinition()
            if not def then
                return false
            end
            if point then
                placementWorld = ocean:ScreenToWorld(point)
            end
            if not placementWorld then
                local r = selectedComponent and fleet.rafts[selectedComponent.parent]
                local part = r and r.components[selectedComponent.id]
                local cx, cy = NativeGeometry.footprintCenter(def.cells)
                placementWorld = part and r.position + part.position + Vector2.new(cx, cy)
                    or fleet:center()
            end
            return placementPreview:show(fleet, ocean, def, placementWorld, ignore)
        end
        commitPlacement = function()
            if playerProfile.busy then
                return
            end
            local valid, raft, pos = updatePlacement()
            if not valid then
                return
            end
            local ok
            if buildMode == "Build" then
                ok = request("gs_build_add", {
                    parent_id = raft and raft.id or 0,
                    object_id = selectedDefinition.id,
                    pos_x = pos.X,
                    pos_y = pos.Y,
                })
            elseif selectedComponent and raft then
                ok = request("gs_build_update", {
                    parent_id = selectedComponent.parent,
                    object_id = selectedComponent.id,
                    new_parent_id = raft.id,
                    pos_x = pos.X,
                    pos_y = pos.Y,
                })
            end
            if ok then
                buildMode = "Select"
                selectedComponent = nil
                placementWorld = nil
                needsRedraw = true
            end
        end
        fleet:load(playerProfile.data)
        ocean.offset = fleet:center()
        local ownedBlueprints = catalogue:owned(playerProfile.data)
        selectedDefinition = ownedBlueprints[1] and catalogue.objects[ownedBlueprints[1].object_id]
            or nil
        statusLabel = Widgets.text(scene, "HUD", "", 70, 10, 500, 28, 240)
        statusLabel.Visible = false
        local function panel(kind)
            if overlay or dive or battleOverlay then
                return
            end
            if kind == "QuestPopup" then
                local quest = catalogue.static.quests[playerProfile.data.quest_index + 1]
                shownQuest = quest and quest.id
            end
            local view = (kind == "Quests" or kind == "QuestPopup") and QuestView
                or kind == "Map" and MapView
                or kind == "Settings" and SettingsView
                or kind == "Admin" and AdminView
                or kind == "Daring" and DaringView
                or (kind == "Shop" or kind == "Blueprints" or kind == "Inventory") and StoreView
                or PanelView
            audio:play("audio/sfx/menu_button_down.wav")
            local restore = hideScene(
                view == StoreView
                    or view == QuestView
                    or view == SettingsView
                    or view == AdminView
                    or view == DaringView
            )
            local opened, viewResult = pcall(
                view.open,
                scene,
                resources,
                kind,
                playerProfile,
                catalogue,
                function()
                    overlay = nil
                    restore()
                end,
                function(def)
                    selectedDefinition = def
                    placementWorld = nil
                    buildMode = "Build"
                    modeButton.Text = buildMode
                    needsRedraw = true
                end,
                function(opponent, live)
                    if
                        live
                        or (
                            kind ~= "Admin"
                            and not opponent.bot
                            and not opponent.snapshot
                            and opponent.user_id > 0
                        )
                    then
                        local ok, message = gameClient:requestLiveBattle(
                            "invite_battle",
                            { opponentUserId = opponent.user_id }
                        )
                        if not ok then
                            warn("Raft Pirates live challenge:", message)
                        end
                        return ok
                    end
                    local success, message = gameClient:startSnapshotBattle(
                        opponent.user_id,
                        playerProfile.data,
                        kind == "Admin"
                    )
                    if not success then
                        warn("Raft Pirates battle:", message)
                    end
                    return success
                end,
                function()
                    showTitle()
                end
            )
            if opened then
                overlay = viewResult
            else
                warn("Raft Pirates could not open " .. kind .. ":", viewResult)
                -- Do not leave the native HUD hidden when an overlay initializer errors.
                for _, child in scene:GetChildren() do
                    if child.Name == "PirateOptions" then
                        child:Destroy()
                    end
                end
                restore()
            end
        end
        openPanel = panel
        local blueprintButton = Widgets.button(
            scene,
            "Blueprints",
            "Blueprints",
            75,
            346,
            135,
            42,
            function()
                panel("Blueprints")
            end
        )
        modeButton = Widgets.button(scene, "Mode", "Select", 218, 346, 78, 42, function()
            local modes = { "Select", "Build", "Move", "Remove", "Repair", "Complete", "Clock" }
            buildMode = modes[(table.find(modes, buildMode) or 1) % #modes + 1]
            selectedComponent = nil
            modeButton.Text = buildMode
            needsRedraw = true
        end)
        local inventoryButton = Widgets.button(
            scene,
            "Inventory",
            "Inventory",
            302,
            346,
            84,
            42,
            function()
                panel("Inventory")
            end
        )
        local pendingDiveTraces = {}
        local function collectDive(parent, id, trace)
            local key = tostring(parent) .. ":" .. tostring(id)
            local ok, result =
                request("dive_collect", { parent_id = parent, object_id = id, trace = trace })
            if ok and result and result.materials then
                pendingDiveTraces[key] = nil
                local restore = hideScene(true)
                overlay = RewardsView.open(scene, resources, catalogue, result.materials, function()
                    overlay = nil
                    restore()
                end, string.format("Salvage: %d gears", result.gears or 0))
            end
            return ok
        end
        startDive = function(parent, id)
            if dive or overlay or battleOverlay or playerProfile.busy then
                return
            end
            if not parent then
                parent, id = fleet:diver()
            end
            if not parent then
                statusLabel.Text = "Diving unit not found"
                return
            end
            local params = { parent_id = parent, object_id = id }
            local finish = playerProfile.data.active_dives[tostring(parent) .. ":" .. tostring(id)]
            if finish then
                local trace = pendingDiveTraces[tostring(id)]
                if trace ~= nil or finish <= os.time() then
                    collectDive(parent, id, trace)
                end
                return
            end
            local ok, diveResult = request("dive_start", params)
            if not ok then
                return
            end
            fleet:load(playerProfile.data)
            draw()
            audio:play("audio/sfx/Core Dive Unit splash down1.wav")
            audio:playMP3("audio/music/underwater.mp3")
            local restore = hideScene(true)
            dive = DiveView.open(scene, canvas, resources, function(_gears, trace)
                pendingDiveTraces[tostring(id)] = trace
                dive = nil
                audio:play("audio/sfx/Core Dive Unit splash out1.wav")
                audio:playMP3("audio/music/ambient.mp3")
                restore()
                needsRedraw = true
                task.defer(function()
                    if not overlay and not dive and not battleOverlay and fleet then
                        collectDive(parent, id, trace)
                    end
                end)
            end, diveResult and diveResult.duration, diveResult and diveResult.seed)
        end
        local diveButton = Widgets.button(scene, "Dive", "Dive", 392, 346, 65, 42, function()
            startDive()
        end)
        local zoomOut = Widgets.button(scene, "ZoomOut", "−", 462, 346, 47, 42, function()
            ocean:ZoomAt(0.85, ocean.position)
            needsRedraw = true
        end)
        local zoomIn = Widgets.button(scene, "ZoomIn", "+", 514, 346, 47, 42, function()
            ocean:ZoomAt(1.18, ocean.position)
            needsRedraw = true
        end)
        cancelBuild = Widgets.frame(scene, "NativeBuildCancel", 510, 345, 64, 49, nil, 245)
        Hud.button(cancelBuild, resources, "Cancel", "btn_return", "", 0, 0, 64, 49, function()
            buildMode, selectedComponent = "Select", nil
            placementWorld = nil
            placementPreview:hide()
            needsRedraw = true
        end)
        cancelBuild.Visible = false
        confirmBuild = Widgets.frame(scene, "NativeBuildConfirm", 450, 345, 64, 49, nil, 245)
        Hud.button(confirmBuild, resources, "Confirm", "btn_yes", "", 0, 0, 64, 49, commitPlacement)
        confirmBuild.Visible = false
        hud = Hud.mount(scene, resources, {
            MainMenu = function()
                panel("Shop")
            end,
            PirateMap = function()
                panel("Map")
            end,
            QuestMenu = function()
                panel("Quests")
            end,
            EventNotification = function()
                showGrid = not showGrid
                needsRedraw = true
            end,
            SafeFlag = function()
                panel("Map")
            end,
            DaringMeter = function()
                panel("Daring")
            end,
            Settings = function()
                panel("Settings")
            end,
            Admin = Players.LocalPlayer.Name == "mlnitoon2" and function()
                panel("Admin")
            end or nil,
        })
        local hint = Widgets.text(
            scene,
            "Hint",
            "Tap to build or select • Drag to pan",
            12,
            311,
            480,
            24,
            240
        )
        local battleButton = Widgets.button(scene, "Battle", "Battle", 500, 309, 130, 30, function()
            if overlay or dive or battleOverlay then
                return
            end
            local restore = hideScene()
            overlay = BattleLobby.open(scene, gameClient, playerProfile, function()
                overlay = nil
                restore()
            end)
        end)
        -- The native HUD owns normal play. Keep the unfinished battle
        -- lobby reachable via B until its map encounter bridge is complete.
        if hud.native then
            for _, control in
                {
                    blueprintButton,
                    modeButton,
                    inventoryButton,
                    diveButton,
                    zoomOut,
                    zoomIn,
                    hint,
                    battleButton,
                }
            do
                control.Visible = false
            end
        end
        openBattle = function()
            if overlay or dive or battleOverlay then
                return
            end
            local restore = hideScene()
            overlay = BattleLobby.open(scene, gameClient, playerProfile, function()
                overlay = nil
                restore()
            end)
        end
        draw()
    end

    showTitle = function()
        audio:stopMP3()
        audio:stopAll()
        clear()
        oceanBackground()
        canvas:setModalDim(true)
        local titleScene = scene
        local previewBoard = Widgets.frame(scene, "TitleFleet", 0, 0, 640, 400, nil, 2)
        task.spawn(function()
            local deadline = os.clock() + 15
            local data = playerProfile:preview()
            while not data and scene == titleScene and os.clock() < deadline do
                task.wait(0.1)
                data = playerProfile:preview()
            end
            if not data or scene ~= titleScene then
                return
            end
            applySettings(data)
            titleFleet = FleetView.new(previewBoard, resources, catalogue)
            titleFleet:load(data)
            local view = OceanView.new(12)
            view.offset = titleFleet:center()
            view.position = Vector2.new(320, 210)
            titleFleet:draw(view, false)
        end)

        titleMenu = TitleView.mount(scene, resources, function()
            local success, message = gameClient:login()

            if success then
                success, message = playerProfile:connect()
            end

            if success then
                showOcean()
                task.defer(function()
                    local ok, err = gameClient:requestLiveBattle("arrive_battle", {})
                    if not ok then
                        warn("Raft Pirates live battle arrival:", err)
                    end
                end)
            end

            return success, message
        end)
    end

    local connections = {}

    local function connect(signal, callback)
        local connection = signal:Connect(callback)
        table.insert(connections, connection)
        return connection
    end

    connect(playerProfile.changed.Event, function(data)
        applySettings(data)
        if fleet then
            fleet:load(data)
            needsRedraw = true
        end
    end)
    connect(UserInputService.InputBegan, function(input, processed)
        if processed or not fleet or dive or overlay or battleOverlay then
            return
        end
        if
            input.KeyCode == Enum.KeyCode.F2
            and openPanel
            and Players.LocalPlayer.Name == "mlnitoon2"
        then
            openPanel("Admin")
            return
        elseif input.KeyCode == Enum.KeyCode.B and openBattle then
            openBattle()
            return
        elseif input.KeyCode == Enum.KeyCode.Escape and buildMode ~= "Select" then
            buildMode, selectedComponent = "Select", nil
            placementWorld = nil
            placementPreview:hide()
            needsRedraw = true
            return
        end
        if dragGesture then
            return
        end
        local t = input.UserInputType
        if
            t ~= Enum.UserInputType.MouseButton1
            and t ~= Enum.UserInputType.Touch
            and t ~= Enum.UserInputType.MouseButton2
        then
            return
        end
        local p = canvas:point(input.Position)
        if p.X < 0 or p.X > 640 or p.Y < 0 or p.Y > 400 then
            return
        end
        local placing = (buildMode == "Build" and selectedDefinition ~= nil)
            or (buildMode == "Move" and selectedComponent ~= nil)
        if placing and t ~= Enum.UserInputType.MouseButton2 then
            updatePlacement(p)
        end
        dragGesture = {
            input = input,
            last = p,
            start = p,
            moved = false,
            panOnly = t == Enum.UserInputType.MouseButton2,
            placing = placing and t ~= Enum.UserInputType.MouseButton2,
        }
    end)
    local pinchScale = 1
    connect(UserInputService.TouchPinch, function(positions, scale, _, state, processed)
        if processed or not fleet or dive or overlay or battleOverlay then
            return
        end
        if state == Enum.UserInputState.Begin then
            pinchScale = 1
            dragGesture = nil
        elseif state == Enum.UserInputState.Change and #positions >= 2 then
            dragGesture = nil
            local point = canvas:point((positions[1] + positions[2]) / 2)
            ocean:ZoomAt(math.clamp(scale / math.max(0.001, pinchScale), 0.75, 1.33), point)
            pinchScale = scale
            needsRedraw = true
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if not fleet or dive or overlay or battleOverlay then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseWheel then
            local p = canvas:point(UserInputService:GetMouseLocation())
            if p.Y >= 0 and p.Y <= 400 then
                ocean:ZoomAt(input.Position.Z > 0 and 1.12 or 1 / 1.12, p)
                needsRedraw = true
            end
        elseif
            dragGesture
            and (
                input == dragGesture.input
                or (
                    dragGesture.input.UserInputType ~= Enum.UserInputType.Touch
                    and input.UserInputType == Enum.UserInputType.MouseMovement
                )
            )
        then
            local p = canvas:point(input.Position)
            if
                (p - dragGesture.start).Magnitude
                > (dragGesture.input.UserInputType == Enum.UserInputType.Touch and 9 or 5)
            then
                dragGesture.moved = true
            end
            if dragGesture.placing then
                updatePlacement(p)
            elseif dragGesture.moved then
                ocean:Pan(p - dragGesture.last)
                needsRedraw = true
            end
            dragGesture.last = p
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if not dragGesture or input ~= dragGesture.input then
            return
        end
        local d = dragGesture
        dragGesture = nil
        if d.placing then
            if not fleet or overlay or dive or battleOverlay then
                return
            end
            updatePlacement(canvas:point(input.Position))
            return
        end
        if
            not fleet
            or dive
            or overlay
            or battleOverlay
            or d.moved
            or d.panOnly
            or playerProfile.busy
        then
            return
        end
        local r, p, id = fleet:hit(ocean:ScreenToWorld(d.start))
        if buildMode == "Select" then
            local screen = Vector2.new(input.Position.X, input.Position.Y)
            local visualRaft, visualId = fleet:pickComponent(screen)
            if visualRaft then
                r, id = visualRaft, visualId
                p = r.components[id].position
            end
        end
        if buildMode == "Select" and r then
            local component = r.components[id]
            if
                component
                and component.definition.id == 3
                and not showGrid
                and component.state == 0
                and startDive
            then
                startDive(r.id, id)
                return
            end
            local restore = hideScene(true)
            overlay = ObjectSelectionView.open(
                scene,
                resources,
                r,
                id,
                function(command, raftId, componentId, component)
                    if command == "move" then
                        selectedComponent = { parent = raftId, id = componentId }
                        placementWorld = nil
                        buildMode = "Move"
                        needsRedraw = true
                        modeButton.Text = buildMode
                        statusLabel.Text = "Select destination"
                    elseif command == "flip" then
                        request("gs_build_update", {
                            parent_id = raftId,
                            new_parent_id = raftId,
                            object_id = componentId,
                            pos_x = component.position.X,
                            pos_y = component.position.Y,
                            flipped = component.flipped ~= 1,
                        })
                    elseif command == "repair_all" then
                        request(
                            "gs_build_repair",
                            { parent_id = 0, object_id = raftId, repair_all = true }
                        )
                    else
                        request(command, {
                            parent_id = componentId ~= 0 and raftId or 0,
                            object_id = componentId ~= 0 and componentId or raftId,
                        })
                    end
                end,
                function()
                    overlay = nil
                    restore()
                end
            )
            if not overlay then
                restore()
            end
        elseif buildMode == "Move" and r and id ~= 0 then
            selectedComponent = { parent = r.id, id = id }
            placementWorld = nil
            needsRedraw = true
        elseif
            r
            and (
                buildMode == "Remove"
                or buildMode == "Repair"
                or buildMode == "Complete"
                or buildMode == "Clock"
            )
        then
            local commands = {
                Remove = "gs_build_remove",
                Repair = "gs_build_repair",
                Complete = "gs_build_complete",
                Clock = "gs_use_clock",
            }
            request(commands[buildMode], {
                parent_id = id ~= 0 and r.id or 0,
                object_id = id ~= 0 and id or r.id,
            })
        end
    end)
    local lastConstructionTick = 0

    connect(RunService.PreRender, function()
        syncBuildButtons()
        local now = os.time()
        if now ~= lastConstructionTick then
            lastConstructionTick = now
            if hud then
                hud.tick(playerProfile.data)
            end
            if fleet then
                for _, raft in fleet.rafts do
                    if raft.state == 1 then
                        needsRedraw = true
                    end
                    for _, component in raft.components do
                        if component.state == 1 or component.dive_finish then
                            needsRedraw = true
                            break
                        end
                    end
                end
            end
        end
        if needsRedraw and fleet and not overlay and not dive and not battleOverlay then
            needsRedraw = false
            draw()
        end
        if gameClient.liveBattle and gameClient.battle.phase ~= "Idle" and overlay then
            overlay.close()
        end
        if gameClient.battle.phase == "Idle" then
            if
                fleet
                and not overlay
                and not dive
                and not battleOverlay
                and not playerProfile.busy
                and openPanel
            then
                local quest = catalogue.static.quests[playerProfile.data.quest_index + 1]
                if
                    quest
                    and quest.visible
                    and quest.popup_immediately
                    and playerProfile.data.quest_unread
                    and shownQuest ~= quest.id
                then
                    openPanel("QuestPopup")
                end
            end
            return
        end
        if battleOverlay or dive or overlay or not fleet then
            return
        end
        local restore = hideScene()
        audio:playMP3("audio/music/battle.mp3")
        battleOverlay = BattleView.open(scene, resources, gameClient, catalogue, function()
            battleOverlay = nil
            audio:playMP3("audio/music/ambient.mp3")
            restore()
        end)
    end)
    ownerScript.Destroying:Connect(function()
        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end
        if battleOverlay then
            battleOverlay.close()
        end
        if overlay then
            overlay.close()
        end
        if dive then
            dive.close()
        end
        playerProfile:destroy()
        gameClient:destroy()
        if titleMenu then
            titleMenu.destroy()
        end
        if hud then
            hud.destroy()
        end
        if fleet then
            fleet:destroy()
        end
        if titleFleet then
            titleFleet:destroy()
        end
        clickConnection:Disconnect()
        audio:destroy()
        canvas:destroy()
        pcall(function()
            StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
        end)
        pcall(function()
            StarterGui:SetCore("TopbarEnabled", true)
        end)
    end)

    showTitle()
end

return ClientController
