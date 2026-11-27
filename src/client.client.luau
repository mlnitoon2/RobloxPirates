local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Hydra = require(ReplicatedStorage:WaitForChild("Hydra"))
local Pirates = ReplicatedStorage:WaitForChild("Pirates")
local OceanView = require(Pirates.OceanView)
local Widgets = require(Pirates.Widgets)
local DiveView = require(Pirates.DiveView)
local FleetView = require(Pirates.FleetView)
local Catalogue = require(Pirates.Catalogue)
local ProfileClient = require(Pirates.ProfileClient)
local PanelView = require(Pirates.PanelView)
local Hud = require(Pirates.Hud)
local GameClient = require(Pirates.GameClient)
local BattleView = require(Pirates.BattleView)
local gameClient = GameClient.new()
local profile = ProfileClient.new()
local catalogue = Catalogue.new(require(ReplicatedStorage.StaticData))
local resources = Hydra.Resources.new(require(ReplicatedStorage.Generated), require(ReplicatedStorage.AssetIds))
local canvas = Hydra.Canvas.new(Players.LocalPlayer:WaitForChild("PlayerGui"), 640, 400)
local root = canvas.root
local ocean = OceanView.new(23)
local scene, titleMenu, hud, board, fleet, info, modeButton
local overlay, dive, battleOverlay
local mode, selected, picked = "Build", nil, nil
local showGrid = false
local drag
local dirty = false

local function draw()
    if not fleet or not profile.data then
        return
    end
    local bp = fleet:draw(ocean, showGrid)
    info.Text = string.format(
        "BP %d  |  Gold %d  |  %s",
        bp,
        profile.data.materials["4"] or 0,
        mode == "Build" and (selected and selected.name or "Select blueprint") or mode
    )
end

local function clear()
    if titleMenu then
        titleMenu:destroy()
        titleMenu = nil
    end
    if hud then
        hud.destroy()
        hud = nil
    end
    if fleet then
        fleet:destroy()
        fleet = nil
    end
    if scene then
        scene:Destroy()
    end
    scene = Widgets.frame(root, "Scene", 0, 0, 640, 400, nil, 1)
    board = nil
    drag = nil
end

local function hideScene()
    local hidden = {}
    for _, child in ipairs(scene:GetChildren()) do
        if child:IsA("GuiObject") and child.Visible then
            child.Visible = false
            table.insert(hidden, child)
        end
    end
    return function()
        for _, child in ipairs(hidden) do
            if child.Parent then
                child.Visible = true
            end
        end
        dirty = true
    end
end

local function request(command, params)
    local ok, message, result = profile:request(command, params)
    if not ok and info then
        info.Text = message
    end
    return ok, result
end

local function showOcean()
    clear()
    scene.BackgroundColor3 = Color3.fromRGB(21, 92, 125)
    scene.BackgroundTransparency = 0
    board = Widgets.frame(scene, "Ocean", 0, 0, 640, 400, nil, 2)
    fleet = FleetView.new(board, resources, catalogue)
    fleet:load(profile.data)
    local owned = catalogue:owned(profile.data)
    selected = owned[1] and catalogue.objects[owned[1].object_id] or nil
    info = Widgets.text(scene, "HUD", "", 70, 10, 500, 28, 240)
    local function panel(kind)
        if overlay or dive or battleOverlay then
            return
        end
        local restore = hideScene()
        overlay = PanelView.open(scene, resources, kind, profile, catalogue, function()
            overlay = nil
            restore()
        end, function(def)
            selected = def
            mode = "Build"
            modeButton.Text = mode
            dirty = true
        end)
    end
    Widgets.button(scene, "Blueprints", "Blueprints", 75, 346, 135, 42, function()
        panel("Blueprints")
    end)
    modeButton = Widgets.button(scene, "Mode", "Build", 218, 346, 78, 42, function()
        local modes = { "Build", "Move", "Remove", "Repair", "Complete", "Clock" }
        mode = modes[(table.find(modes, mode) or 1) % #modes + 1]
        picked = nil
        modeButton.Text = mode
        dirty = true
    end)
    Widgets.button(scene, "Inventory", "Inventory", 302, 346, 84, 42, function()
        panel("Inventory")
    end)
    Widgets.button(scene, "Dive", "Dive", 392, 346, 65, 42, function()
        if dive or overlay or battleOverlay or profile.busy then
            return
        end
        local parent, id = fleet:diver()
        if not parent then
            info.Text = "Diving unit not found"
            return
        end
        local params = { parent_id = parent, object_id = id }
        local finish = profile.data.active_dives[tostring(parent) .. ":" .. tostring(id)]
        if finish then
            request("dive_collect", params)
            return
        end
        local ok = request("dive_start", params)
        if not ok then
            return
        end
        local restore = hideScene()
        dive = DiveView.open(scene, canvas, resources, function(_gears)
            -- Client minigame score is cosmetic. The server determines rewards.
            dive = nil
            restore()
            request("dive_collect", params)
        end)
    end)
    Widgets.button(scene, "ZoomOut", "−", 462, 346, 47, 42, function()
        ocean:ZoomAt(0.85, ocean.position)
        dirty = true
    end)
    Widgets.button(scene, "ZoomIn", "+", 514, 346, 47, 42, function()
        ocean:ZoomAt(1.18, ocean.position)
        dirty = true
    end)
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
            dirty = true
        end,
    })
    Widgets.text(scene, "Hint", "Tap to build or select • Drag to pan", 12, 311, 616, 24, 240)
    draw()
end

local function showTitle()
    clear()
    local original = resources:menu("menus/title.xml")
    local cell = resources:raw("gfx/menu/title_raft_pirates.png")
    local art = cell.w > 0 and resources:image(cell.image) ~= ""
    if original and art then
        titleMenu = Hydra.MenuRedux.mount(scene, resources, original, {}, 640, 400)
    end
    local title = Widgets.text(scene, "Title", "ROBLOX PIRATES", 0, 95, 640, 68, 245)
    title.TextSize = 36
    title.Visible = not art
    local status = Widgets.text(scene, "LoginStatus", "", 0, 296, 640, 32, 245)
    local busy = false
    Hud.button(
        scene,
        resources,
        "SetSail",
        "btn_set_sail",
        "SET SAIL",
        230,
        240,
        180,
        48,
        function()
            if busy then
                return
            end
            busy = true
            status.Text = "Signing in…"
            local ok, message = gameClient:login()
            if ok then
                ok, message = profile:connect()
            end
            if ok then
                showOcean()
            else
                status.Text = message or "Login failed"
                busy = false
            end
        end
    )
end
local connections = {}

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end
connect(profile.changed.Event, function(data)
    if fleet then
        fleet:load(data)
        dirty = true
    end
end)
connect(UserInputService.InputBegan, function(input, processed)
    if processed or not fleet or dive or overlay or battleOverlay then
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
    if p.X < 0 or p.X > 640 or p.Y < 42 or p.Y > 310 then
        return
    end
    drag = { input = input, last = p, start = p, moved = false, panOnly = t
        == Enum.UserInputType.MouseButton2 }
end)
connect(UserInputService.InputChanged, function(input)
    if not fleet or dive or overlay or battleOverlay then
        return
    end
    if input.UserInputType == Enum.UserInputType.MouseWheel then
        local p = canvas:point(UserInputService:GetMouseLocation())
        if p.Y >= 42 and p.Y <= 310 then
            ocean:ZoomAt(input.Position.Z > 0 and 1.12 or 1 / 1.12, p)
            dirty = true
        end
    elseif
        drag
        and (
            input == drag.input
            or (
                drag.input.UserInputType ~= Enum.UserInputType.Touch
                and input.UserInputType == Enum.UserInputType.MouseMovement
            )
        )
    then
        local p = canvas:point(input.Position)
        if (p - drag.start).Magnitude > 5 then
            drag.moved = true
        end
        if drag.moved then
            ocean:Pan(p - drag.last)
            dirty = true
        end
        drag.last = p
    end
end)
connect(UserInputService.InputEnded, function(input)
    if not drag or input ~= drag.input then
        return
    end
    local d = drag
    drag = nil
    if not fleet or dive or overlay or battleOverlay or d.moved or d.panOnly or profile.busy then
        return
    end
    local r, p, id = fleet:hit(ocean:ScreenToWorld(d.start))
    if mode == "Build" and selected then
        if selected.type == 0 and not r then
            request(
                "gs_build_add",
                { parent_id = 0, object_id = selected.id, pos_x = p.X, pos_y = p.Y }
            )
        elseif selected.type == 1 and r then
            request(
                "gs_build_add",
                { parent_id = r.id, object_id = selected.id, pos_x = p.X, pos_y = p.Y }
            )
        end
    elseif mode == "Move" and r then
        if picked then
            local ok = request(
                "gs_build_update",
                {
                    parent_id = picked.parent,
                    object_id = picked.id,
                    new_parent_id = r.id,
                    pos_x = p.X,
                    pos_y = p.Y,
                }
            )
            if ok then
                picked = nil
            end
        elseif id ~= 0 then
            picked = { parent = r.id, id = id }
            info.Text = "Select destination"
        end
    elseif r and (mode == "Remove" or mode == "Repair" or mode == "Complete" or mode == "Clock") then
        local commands = {
            Remove = "gs_build_remove",
            Repair = "gs_build_repair",
            Complete = "gs_build_complete",
            Clock = "gs_use_clock",
        }
        request(commands[mode], {
            parent_id = id ~= 0 and r.id or 0,
            object_id = id ~= 0 and id or r.id,
        })
    end
end)
connect(RunService.PreRender, function()
    if dirty and fleet and not overlay and not dive and not battleOverlay then
        dirty = false
        draw()
    end
    if gameClient.battle.phase == "Idle" or battleOverlay or dive or overlay or not fleet then
        return
    end
    local restore = hideScene()
    battleOverlay = BattleView.open(scene, resources, gameClient, function()
        battleOverlay = nil
        restore()
    end)
end)
script.Destroying:Connect(function()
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
    profile:destroy()
    gameClient:destroy()
    if titleMenu then
        titleMenu:destroy()
    end
    if hud then
        hud.destroy()
    end
    if fleet then
        fleet:destroy()
    end
    canvas:destroy()
end)
showTitle()
