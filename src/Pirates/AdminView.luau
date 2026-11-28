-- Three-row, wrapping slide-in cheat selector from retail cheatmenu.xml.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Widgets = require(script.Parent.Widgets)
local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local AdminView = {}
local names = {
    "fast_build",
    "fill_fighters",
    "fill_fighters_realistic",
    "get_lots_of_stuff",
    "clear_quests",
    "start_battle",
    "repair_all",
    "attack_me",
    "all_blueprints",
    "loaded_dice",
    "unloaded_dice",
    "log_out",
    "reset_everything",
    "ping_sonar",
    "player_dup",
}

function AdminView.open(
    parent,
    resources,
    _kind,
    profile,
    _catalogue,
    onClose,
    _onSelect,
    onAttack,
    onLogout
)
    if Players.LocalPlayer.Name ~= "mlnitoon2" then
        task.defer(onClose)
        return { close = function() end }
    end
    local root = Widgets.frame(parent, "CheatMenu", 0, 0, 640, 400, nil, 350)
    local panel = Widgets.frame(root, "DialogPopup", 640, 0, 256, 400, nil, 350)
    local cell = resources:cell("menu_popup_half", "menu_popup_half")
        or resources:raw("gfx/menu/menu_popup_half.png")
    local bg = Hydra.Sprite.new(panel, resources)
    if cell then
        bg:setCell(cell)
        bg:pose(0, 0, 256 / (cell.ow or cell.w), 400 / (cell.oh or cell.h), 0, 1, 350)
    end
    TweenService:Create(panel, TweenInfo.new(0.2), { Position = UDim2.fromOffset(384, 0) }):Play()
    local start = 1
    local current = names
    local heading = "Cheat Menu"
    local targetAction
    local battleTargets = {}
    local closed, busy = false, false
    local confirmation
    local contents = Widgets.frame(panel, "children", 0, 0, 256, 400, nil, 355)
    local function close()
        if closed then
            return
        end
        closed = true
        root:Destroy()
        onClose()
    end
    local function text(value, x, y, w, h, fontName, z)
        local font = resources.data.fonts[fontName] or resources.data.fonts.rp_font_title
        local label = Hydra.BitmapFont.new(contents, resources, font)
        label.root.Position = UDim2.fromOffset(x, y)
        label.root.Size = UDim2.fromOffset(w, h)
        label:draw(value, w, h, 0.75, true, true, "CENTER", Color3.new(1, 1, 1), z, 1, true)
    end
    local function art(name, x, y, w, h, callback)
        local c = resources:cell("rp_menu", name) or resources:raw("gfx/menu/" .. name .. ".png")
        if name == "menu_overlay_tab" and not c then
            local panel = Widgets.frame(contents, "CheatMenuButton", x, y, w, h, nil, 365)
            Hydra.NineSlice.new(
                panel,
                resources,
                resources:raw("gfx/menu/popup_bg.png"),
                { left = 16, right = 16, top = 16, bottom = 16 },
                w,
                h,
                365
            )
        end
        local button = Widgets.button(contents, name, "", x, y, w, h, callback)
        button.BackgroundTransparency = 1
        button.ZIndex = 380
        if c then
            local s = Hydra.Sprite.new(contents, resources)
            s:setCell(c)
            s:pose(x, y, w / (c.ow or c.w), h / (c.oh or c.h), 0, 1, 365)
        end
    end
    local redraw
    local function act(name)
        if busy then
            return
        end
        if targetAction == "sonar_results" then
            return
        end
        if targetAction then
            if targetAction == "start_battle" then
                local id = battleTargets[name]
                if not id then
                    return
                end
                busy = true
                local ok = onAttack and onAttack({ user_id = id })
                busy = false
                if ok then
                    close()
                else
                    heading = "Opponent unavailable"
                    redraw()
                end
                return
            end
            busy = true
            local ok, message =
                profile:request("admin_cheat", { type = targetAction, target = name })
            busy = false
            if ok then
                close()
            else
                heading = message
                redraw()
            end
            return
        end
        if name == "start_battle" or name == "player_dup" then
            targetAction = name
            current = {}
            start = 1
            if name == "start_battle" then
                busy = true
                local ok, message, result = profile:request("world_map", {})
                busy = false
                battleTargets = {}
                if ok then
                    for _, row in result and result.infos or {} do
                        local label = row.display_name .. " (" .. row.battle_points .. " BP)"
                        if battleTargets[label] then
                            label ..= " #" .. row.user_id
                        end
                        battleTargets[label] = row.user_id
                        table.insert(current, label)
                    end
                else
                    heading = message
                end
            else
                for _, player in Players:GetPlayers() do
                    if player ~= Players.LocalPlayer then
                        table.insert(current, player.Name)
                    end
                end
            end
            table.sort(current)
            heading = name
            redraw()
            return
        end
        if name == "reset_everything" and confirmation ~= name then
            confirmation = name
            heading = "Select reset again to confirm"
            redraw()
            return
        end
        busy = true
        local ok, message, result = profile:request("admin_cheat", { type = name, target = "" })
        busy = false
        if ok and name == "ping_sonar" then
            current = {}
            targetAction = "sonar_results"
            heading = "Sonar results"
            start = 1
            for _, row in (result and result.infos or {}) do
                table.insert(
                    current,
                    row.display_name .. " - " .. tostring(row.battle_points) .. " BP"
                )
            end
            redraw()
            return
        end
        if ok then
            close()
            if name == "log_out" and onLogout then
                onLogout()
            end
        else
            heading = message
            redraw()
        end
    end
    redraw = function()
        if closed then
            return
        end
        contents:ClearAllChildren()
        text(heading, 8, 8, 240, 42, "rp_font_title", 375)
        for i = 1, math.min(3, #current) do
            local name = current[(start + i - 2) % #current + 1]
            local y = 55 + (i - 1) * 100
            art("menu_overlay_tab", 8, y, 240, 68, function()
                act(name)
            end)
            text(name, 12, y + 7, 232, 54, "blue_highway", 375)
        end
        if #current == 0 then
            text("No online players", 8, 150, 240, 50, "blue_highway", 375)
        end
        if #current > 3 then
            art("btn_arrow_up", 90, 340, 32, 32, function()
                start = (start - 2) % #current + 1
                redraw()
            end)
            art("btn_arrow_down", 134, 340, 32, 32, function()
                start = start % #current + 1
                redraw()
            end)
        end
        art("btn_return", 8, 354, 40, 40, close)
    end
    redraw()
    return { close = close }
end
return AdminView
