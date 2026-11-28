local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hydra = require(ReplicatedStorage.Hydra)
local NativeTuning = require(ReplicatedStorage.StaticData.tuning)
local Widgets = require(script.Parent.Widgets)
local BattleRafts = require(script.Parent.BattleRafts)
local BattlePlacementView = require(script.Parent.BattlePlacementView)
local BattleMenus = require(script.Parent.BattleMenus)
local DiceSlider = require(script.Parent.DiceSlider)
local RewardsView = require(script.Parent.RewardsView)
local BattleView = {}

local MENU_SHEET = "xml_resources/rp_menu.xml"

local function nativeSprite(parent, resources, name, x, y, w, h, z)
    local cell = resources:cell(MENU_SHEET, name)
    if not cell or resources:image(cell.image) == "" then
        return nil
    end
    local s = Hydra.Sprite.new(parent, resources)
    s:setCell(cell)
    s:pose(x, y, w / (cell.ow or cell.w), h / (cell.oh or cell.h), 0, 1, z)
    return s
end

local function nativeText(parent, resources, name, value, x, y, w, h, z)
    local font = resources.data.fonts.rp_font_title
    if font and resources:image(font.image) ~= "" then
        local label = Hydra.BitmapFont.new(parent, resources, font)
        label.root.Name = name
        label.root.Position = UDim2.fromOffset(x, y)
        label.root.Size = UDim2.fromOffset(w, h)
        label:draw(value, w, h, 0.9, false, true, "CENTER", Color3.new(1, 1, 1), z, 1, true)
        return label
    end
    return Widgets.text(parent, name, value, x, y, w, h, z)
end

local function makeMeter(parent, resources, x, color)
    local base = Hydra.Sprite.new(parent, resources)
    local fill = Hydra.Sprite.new(parent, resources)
    local baseCell = resources:cell(MENU_SHEET, "battle_healthbar_base")
    local fillCell = resources:cell(MENU_SHEET, "battle_healthbar_" .. color)
    if base:setCell(baseCell) then
        base:pose(x, 3, 1, 1, 0, 1, 241)
    end
    local label = Widgets.text(parent, "BattlePoints", "", x, 7, 147, 19, 246)
    local name = Widgets.text(parent, "Captain", "", x, 27, 147, 22, 246)
    label.TextColor3 = Color3.new(1, 1, 1)
    name.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0.2
    name.TextStrokeTransparency = 0.2
    local maximum = 1
    local lastValue, lastIdentity
    return function(value, playerName, identity, vip)
        name.Text = (vip and "[VIP] " or "") .. (playerName or "")
        name.TextColor3 = vip and Color3.fromRGB(255, 220, 55) or Color3.new(1, 1, 1)
        if identity ~= lastIdentity then
            lastIdentity = identity
            maximum = math.max(1, value)
            lastValue = nil
        end
        if lastValue == value then
            return
        end
        lastValue = value
        maximum = math.max(maximum, value)
        label.Text = tostring(value) .. " BP"
        local ratio = math.clamp(value / maximum, 0, 1)
        local cropped = fillCell
            and resources:clipCell(fillCell, 0, 0, math.floor(fillCell.w * ratio), fillCell.h)
        if fill:setCell(cropped) then
            fill:pose(x + 2, 6, 1, 1, 0, 1, 242)
        end
    end
end

local function combatRaft(r)
    if r.state ~= 0 or r.bp <= 0 or r.type == 1 or r.type == 41 then
        return false
    end
    for _, p in r.components or {} do
        local id = p.type
        if
            p.state == 0
            and p.bp > 0
            and (id == 2 or id == 4 or (id >= 6 and id <= 38 and id ~= 13 and id ~= 14))
        then
            return true
        end
    end
    return false
end

local function selectedBP(player, id, whole)
    if not player then
        return 0
    end
    if whole then
        local sum = 0
        for _, r in player.rafts do
            if r.state == 0 and r.type ~= 1 and r.type ~= 41 then
                sum += r.bp
                for _, p in r.components do
                    if p.state == 0 then
                        sum += p.bp
                    end
                end
            end
        end
        return sum
    end
    local raft = id and player.rafts[id]
    if not raft then
        return player:currentBP()
    end
    if raft.state == 2 then
        return 0
    end
    local bp = raft.bp
    for _, p in raft.components do
        if p.state == 0 then
            bp += p.bp
        end
    end
    return bp
end

local function ids(p)
    local result = {}
    for id, r in pairs(p and p.rafts or {}) do
        if combatRaft(r) then
            table.insert(result, id)
        end
    end
    table.sort(result)
    return result
end

function BattleView.open(parent, resources, gameClient, catalogue, onClose)
    local b = gameClient.battle
    local sfx = Hydra.SoundEngine.new(resources)
    local lastAudioPhase, lastAudioSequence = nil, 0
    local ROLL_SECONDS = 5 / 3
    local PLAYBACK_SECONDS = 2.5
    local revealRemaining = PLAYBACK_SECONDS - ROLL_SECONDS
    local function diceLimit()
        local cap = b.attacker and NativeTuning.BATTLE_MAX_ATTACK_DICE
            or NativeTuning.BATTLE_MAX_DEFEND_DICE
        return math.max(1, math.min(math.floor(gameClient.player:currentBP() / 2), cap, 8))
    end
    local frame = Widgets.frame(parent, "Battle", 0, 0, 640, 400, nil, 200)
    local background =
        Widgets.frame(frame, "OceanOverscan", 0, 0, 640, 400, Color3.fromRGB(0, 145, 171), 200)
    local canvas = parent.Parent
    local function resizeBackground()
        local w, h =
            canvas:GetAttribute("ViewportWidth") or 640,
            canvas:GetAttribute("ViewportHeight") or 400
        background.Size = UDim2.fromOffset(w, h)
        background.Position = UDim2.fromOffset((640 - w) / 2, (400 - h) / 2)
    end
    resizeBackground()
    local vw = canvas:GetAttributeChangedSignal("ViewportWidth"):Connect(resizeBackground)
    local vh = canvas:GetAttributeChangedSignal("ViewportHeight"):Connect(resizeBackground)
    frame.Destroying:Connect(function()
        vw:Disconnect()
        vh:Disconnect()
    end)
    local grad = Instance.new("UIGradient")
    grad.Color = ColorSequence.new(Color3.fromRGB(0, 165, 188), Color3.fromRGB(0, 109, 144))
    grad.Rotation = 90
    grad.Parent = background
    local divider = nativeSprite(frame, resources, "battle_divider", 292, 0, 55, 384, 300)
    if divider then
        divider.gui.Visible = false
    end
    local intro
    local introShown = false
    local introUntil = 0
    local battleMenus = BattleMenus.new(frame, resources, b)
    local triedResult = false
    local triedSwapSync
    local triedPositioning = false
    local lastPlacementState
    local title = Widgets.text(frame, "Heading", "", 180, 5, 280, 34, 345)
    local info = Widgets.text(frame, "Info", "", 155, 225, 330, 28, 355)
    info.TextStrokeTransparency = 0.15
    info.TextWrapped = true
    local meterRoot = Widgets.frame(frame, "Meters", 0, 32, 640, 54, nil, 240)
    local ownMeter = makeMeter(meterRoot, resources, 5, "green")
    local enemyMeter = makeMeter(meterRoot, resources, 488, "red")
    local ownScene = BattleRafts.new(frame, resources, catalogue, 153)
    local enemyScene = BattleRafts.new(frame, resources, catalogue, 487, true)
    local lastSceneKey = ""
    local lastResultSequence = 0
    local controls = Widgets.frame(frame, "Controls", 0, 240, 640, 160, nil, 340)
    local results = Widgets.frame(frame, "Dice", 0, 0, 640, 230, nil, 210)
    local group = (resources.data.animations or {})["xml_bin/anim_dice.bin"]
    local animations = {}
    local phaseKey = ""
    local count, ownIndex, enemyIndex = 1, 1, 1
    local weaponId, targetId = 0, 0
    local x, y = 1, 0
    local function initialPosition()
        if not gameClient.opponent then
            return
        end
        local enemyCells = {}
        for _, raft in gameClient.opponent.rafts do
            enemyCells[raft.x .. ":" .. raft.y] = raft
        end
        for radius = 1, 12 do
            for dx = -radius, radius do
                for dy = -radius, radius do
                    if math.max(math.abs(dx), math.abs(dy)) ~= radius then
                        continue
                    end
                    local collision, contact = false, false
                    for _, raft in gameClient.player.rafts do
                        local px, py = raft.x + dx, raft.y + dy
                        if enemyCells[px .. ":" .. py] then
                            collision = true
                            break
                        end
                        if raft.state == 0 then
                            for _, delta in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
                                local other = enemyCells[(px + delta[1]) .. ":" .. (py + delta[2])]
                                if other and other.state == 0 then
                                    contact = true
                                end
                            end
                        end
                    end
                    if not collision and contact then
                        x, y = dx, dy
                        return
                    end
                end
            end
        end
    end
    local initializedPosition = false
    local placementView
    local stageHint
    local connection
    local closed = false
    local autoTask = false
    local function clearDice()
        for _, a in pairs(animations) do
            if a.anim then
                a.anim:destroy()
            end
            a.label:Destroy()
        end
        table.clear(animations)
    end
    local function close()
        if closed then
            return
        end
        closed = true
        b:setAutoAttack(false)
        sfx:destroy()
        connection:Disconnect()
        clearDice()
        if placementView then
            placementView:destroy()
        end
        battleMenus:destroy()
        ownScene:destroy()
        enemyScene:destroy()
        frame:Destroy()
        onClose()
    end
    local retreatDialog
    local function dismissRetreat()
        if retreatDialog then
            retreatDialog:Destroy()
            retreatDialog = nil
        end
    end
    local function confirmRetreat()
        if retreatDialog or closed or b.phase == "Over" or b.phase == "Idle" then
            return
        end
        local wasAuto = b.autoAttack
        b:setAutoAttack(false)
        local root =
            Widgets.frame(frame, "RetreatConfirm", 0, 0, 640, 400, Color3.new(0, 0, 0), 600)
        retreatDialog = root
        root.BackgroundTransparency = 0.4
        local blocker = Widgets.button(root, "Blocker", "", 0, 0, 640, 400, function() end)
        blocker.BackgroundTransparency = 1
        blocker.ZIndex = 601
        local panel =
            Widgets.frame(root, "Dialog", 109, 91, 422, 180, Color3.fromRGB(42, 59, 67), 602)
        local cell = resources:raw("gfx/menu/popup_bg.png")
        if cell and resources:image(cell.image) ~= "" then
            Hydra.NineSlice.new(
                panel,
                resources,
                cell,
                { left = 16, right = 16, top = 16, bottom = 16 },
                422,
                180,
                603
            )
        end
        nativeSprite(panel, resources, "tutorial_bird", 350, -36, 80, 80, 605)
        local title = Widgets.text(panel, "Title", "Retreat?", 20, 10, 382, 30, 606)
        title.TextSize = 22
        local fighting = b.phase == "Fighting" or b.resultSequence > 0 or b.phase == "Desynced"
        local message = b.retaliationOffer
                and "Decline retaliation and leave? The original retreating captain pays the retreat fee."
            or fighting and "Leave this battle? Existing damage stays, you forfeit victory rewards, and retreat costs up to 10 gold."
            or "Leave this battle before fighting? There is no gold penalty."
        local label = Widgets.text(panel, "Message", message, 30, 45, 362, 76, 606)
        label.Font = Enum.Font.Gotham
        label.TextWrapped = true
        local busy = false
        local function makeChoice(name, x, yes, action)
            local button = Widgets.button(panel, name, name, x, 125, 86, 44, action)
            button.ZIndex = 607
            local art =
                nativeSprite(button, resources, yes and "btn_green" or "btn_red", 0, 0, 86, 44, 608)
            if art then
                local symbol = nativeSprite(
                    button,
                    resources,
                    yes and "btn_yes" or "btn_no",
                    23,
                    6,
                    40,
                    32,
                    609
                )
                if symbol then
                    button.TextTransparency = 1
                end
            end
        end
        makeChoice("No", 110, false, function()
            if busy then
                return
            end
            dismissRetreat()
            if wasAuto and b.phase == "Fighting" then
                b:setAutoAttack(true)
            end
            phaseKey = nil
        end)
        makeChoice("Yes", 226, true, function()
            if busy then
                return
            end
            busy = true
            if b:retreat() then
                dismissRetreat()
            else
                busy = false
                label.Text = "Retreat failed. Try again or choose No."
            end
        end)
    end
    battleMenus.onRetreat = confirmRetreat
    local function rebuild()
        controls:ClearAllChildren()
        stageHint = nil
        if placementView then
            placementView:destroy()
            placementView = nil
        end
        local function button(name, text, x0, y0, w, fn, icon)
            local button = Widgets.button(controls, name, text, x0, y0, w, 36, fn)
            button.ZIndex = 335
            button.Activated:Connect(function()
                sfx:play("audio/sfx/menu_button_down.wav")
            end)
            local art = nativeSprite(button, resources, icon or "btn_long_green", 0, 0, w, 36, 332)
            if art then
                button.BackgroundTransparency = 1
                button.TextTransparency = 1
                if text ~= "" then
                    nativeText(button, resources, "Caption", text, 0, 0, w, 36, 334)
                end
            end
            return button
        end
        local function backing(x0, y0, w, h)
            local panel = Widgets.frame(
                controls,
                "NativeBottom",
                x0,
                y0,
                w,
                h,
                Color3.fromRGB(8, 28, 31),
                305
            )
            local cell = resources:raw("gfx/menu/popup_bg.png")
            if cell and resources:image(cell.image) ~= "" then
                Hydra.NineSlice.new(
                    panel,
                    resources,
                    cell,
                    { left = 16, right = 16, top = 16, bottom = 16 },
                    w,
                    h,
                    306
                )
            end
        end
        if b.phase == "Encounter" then
            nativeText(
                controls,
                resources,
                "EncounterPrompt",
                "We're under attack! All hands on deck!",
                40,
                12,
                560,
                35,
                340
            )
            button("Attack", "Attack", 155, 55, 150, function()
                b:encounterResponse(true)
            end)
            button("Decline", "Decline", 335, 55, 150, function()
                b:encounterResponse(false)
            end)
        elseif b.phase == "Positioning" and not gameClient.opponent then
            nativeText(
                controls,
                resources,
                "LoadingOpponent",
                "Loading opponent's fleet...",
                40,
                30,
                560,
                35,
                340
            )
        elseif b.phase == "Positioning" and b.animationRemaining > 0 then
            Widgets.text(controls, "Playback", "Resolving battle...", 140, 25, 360, 50, 345).TextStrokeTransparency =
                0.15
        elseif b.phase == "Positioning" and b.attacker and not b.positioned then
            if not initializedPosition then
                initialPosition()
                initializedPosition = true
            end
            stageHint = Widgets.text(
                controls,
                "StageHint",
                "Drag your green fleet beside the red fleet, then confirm.",
                20,
                83,
                600,
                24,
                340
            )
            local valid = false
            local function refresh()
                valid = placementView:show(gameClient.player, gameClient.opponent, x, y)
                if stageHint then
                    stageHint.Text = valid and "Fleets are touching. Confirm to choose a raft."
                        or "Drag the green fleet until it touches the red fleet."
                end
                if battleMenus.positioning then
                    battleMenus:setPlacementState(valid and 0 or 3)
                end
            end
            placementView = BattlePlacementView.new(frame, resources, function(nx, ny)
                if nx ~= x or ny ~= y then
                    x, y = nx, ny
                    refresh()
                end
            end, nil)
            refresh()
            backing(228, 101, 184, 59)
            button("Cancel", "Cancel", 235, 110, 81, function()
                confirmRetreat()
            end, "btn_long_red")
            button("Confirm", "Next", 322, 110, 81, function()
                if valid then
                    b:position(x, y)
                end
            end, "btn_long_green")
        elseif
            b.phase == "Positioning"
            and gameClient.liveBattle
            and not b.attacker
            and not b.positioned
        then
            placementView = BattlePlacementView.new(frame, resources, nil, nil)
            if b.attackPosition then
                x, y = -b.attackPosition.x, -b.attackPosition.y
            end
            placementView:show(gameClient.player, gameClient.opponent, x, y)
            nativeText(
                controls,
                resources,
                "Waiting",
                "Waiting for attacker",
                100,
                105,
                440,
                38,
                335
            )
        elseif b.phase == "Positioning" then
            local own, enemy = ids(gameClient.player), ids(gameClient.opponent)
            local ownId, enemyId
            if b.attackPosition then
                x, y = b.attackPosition.x, b.attackPosition.y
            end
            stageHint = Widgets.text(
                controls,
                "StageHint",
                "Choose your own raft to fight with.",
                20,
                83,
                600,
                24,
                340
            )
            ownId = own[1]
            if gameClient.liveBattle and not b.attacker and b.attackPosition then
                x, y = -b.attackPosition.x, -b.attackPosition.y
            end
            local function refresh()
                placementView:show(gameClient.player, gameClient.opponent, x, y, ownId, enemyId)
                stageHint.Text = ownId
                        and (b.whole and "Whole fleet at risk. Confirm to engage." or "Select your raft, then confirm.")
                    or "Build or repair a combat raft first."
                if battleMenus.positioning then
                    battleMenus:setPlacementState(ownId and 2 or 1)
                end
            end
            placementView = BattlePlacementView.new(frame, resources, nil, function(side, id)
                if not b.whole and side == 1 and table.find(own, id) and not b.pending then
                    ownId = id
                    ownIndex = table.find(own, id) or 1
                    refresh()
                end
            end)
            refresh()
            backing(228, 101, 184, 59)
            button("Cancel", "Cancel", 235, 110, 81, function()
                confirmRetreat()
            end, "btn_long_red")
            button("Confirm", "Fight", 322, 110, 81, function()
                if ownId and not b.pending then
                    if b:selectRafts(ownId) and b.phase == "Positioning" then
                        stageHint.Text = "Waiting for the other pirate..."
                    end
                end
            end, "btn_long_green")
        elseif b.phase == "Fighting" then
            backing(92, 73, 456, 87)
            if b.animationRemaining > 0 or b.pendingSwap then
                Widgets.text(controls, "Playback", "Resolving battle...", 140, 25, 360, 50, 345).TextStrokeTransparency =
                    0.15
            elseif b.waitingRetaliation then
                Widgets.text(
                    controls,
                    "Retaliation",
                    "Waiting for opponent's decision...",
                    0,
                    25,
                    640,
                    50,
                    345
                )
            elseif b.needReady then
                button("Ready", b.swap and "Confirm stance" or "Ready", 210, 35, 220, function()
                    b:ready(b.swap)
                end)
                if b.swap then
                    button("DeclineStance", "Retreat", 440, 55, 150, function()
                        confirmRetreat()
                    end)
                end
            else
                local maxDice = diceLimit()
                count = math.clamp(count, 1, maxDice)
                local label = Widgets.text(
                    controls,
                    "Count",
                    "Dice: " .. count .. " / " .. maxDice,
                    0,
                    0,
                    640,
                    28,
                    240
                )
                local slider = DiceSlider.mount(controls, resources, count, maxDice, function(value)
                    count = value
                    label.Text = "Dice: " .. count .. " / " .. maxDice
                end, 90)
                label.Visible = false
                if slider then
                    slider.Position = UDim2.fromOffset(168, 113)
                end
                if not slider then
                    for i = 1, maxDice do
                        button("Dice" .. i, tostring(i), 16 + (i - 1) * 76, 35, 70, function()
                            count = i
                            label.Text = "Dice: " .. count
                        end)
                    end
                end
                if gameClient.liveBattle and not b.whole then
                    local function choices(player, raftId, weaponsOnly)
                        local list = { { id = 0, name = "Auto" } }
                        local raft = player and player.rafts[raftId]
                        for _, part in raft and raft.components or {} do
                            local def = catalogue.objects[part.type]
                            local id = part.type
                            local weapon = id == 2
                                or id == 4
                                or (
                                    type(id) == "number"
                                    and id >= 6
                                    and id <= 39
                                    and id ~= 13
                                    and id ~= 14
                                    and id ~= 39
                                )
                            if
                                def
                                and part.state == 0
                                and part.bp > 0
                                and (not weaponsOnly or weapon)
                            then
                                table.insert(list, { id = part.id, name = def.name })
                            end
                        end
                        table.sort(list, function(left, right)
                            return left.id < right.id
                        end)
                        return list
                    end
                    local weapons = choices(gameClient.player, b.ownRaft, true)
                    local targets = choices(gameClient.opponent, b.enemyRaft, false)
                    local function selector(name, items, selectedId, x, setter)
                        local index = 1
                        for i, item in items do
                            if item.id == selectedId then
                                index = i
                                break
                            end
                        end
                        setter(items[index].id)
                        local control
                        control = button(
                            name,
                            name .. ": " .. items[index].name,
                            x,
                            34,
                            195,
                            function()
                                index = index % #items + 1
                                setter(items[index].id)
                                control.Text = name .. ": " .. items[index].name
                            end
                        )
                    end
                    selector("Weapon", weapons, weaponId, 5, function(id)
                        weaponId = id
                    end)
                    selector("Target", targets, targetId, 205, function(id)
                        targetId = id
                    end)
                    button("Roll", b.attacker and "Attack" or "Defend", 405, 34, 225, function()
                        b:dice(count, weaponId, targetId)
                    end, "btn_long_red")
                else
                    button("Roll", b.attacker and "Attack" or "Defend", 440, 35, 150, function()
                        b:dice(count)
                    end, "btn_long_red")
                end
            end
        elseif b.phase == "Over" and b.animationRemaining <= 0 then
            button("Plunder", "Continue", 210, 55, 220, function()
                if b.animationRemaining == 0 then
                    b:plunder()
                end
            end)
        end
        if
            b.phase == "Fighting"
            and not b.swap
            and not b.pendingSwap
            and not b.waitingRetaliation
        then
            button(
                "AutoAttack",
                b.autoAttack and (b.attacker and "Manual Attack" or "Manual Defend")
                    or (b.attacker and "Auto Attack" or "Auto Defend"),
                210,
                76,
                220,
                function()
                    b:setAutoAttack(not b.autoAttack)
                    phaseKey = nil
                end,
                b.autoAttack and "btn_long_red" or "btn_long_green"
            )
        end
        if b.phase == "Fighting" or b.phase == "Desynced" then
            button("Retreat", "", 96, 77, 52, function()
                confirmRetreat()
            end, "btn_retreat")
        elseif b.phase == "Positioning" and not battleMenus.positioning and not b.attacker then
            button("Retreat", "", 535, 120, 52, function()
                confirmRetreat()
            end, "btn_retreat")
        end
    end
    connection = RunService.PreRender:Connect(function(dt)
        if b.phase ~= lastAudioPhase then
            lastAudioPhase = b.phase
            if b.phase == "Encounter" or b.phase == "Positioning" then
                sfx:play("audio/sfx/curtain.wav")
            end
        end
        if b.resultSequence > lastAudioSequence then
            lastAudioSequence = b.resultSequence
            sfx:play("audio/sfx/dice_roll.wav", false, 1)
            local sequence = b.resultSequence
            task.delay(ROLL_SECONDS, function()
                if not closed and b.resultSequence == sequence then
                    sfx:play("audio/sfx/dice_bell_temp.wav")
                end
            end)
        end
        ownScene:tickDamage(dt)
        enemyScene:tickDamage(dt)
        if b.phase == "Idle" then
            close()
            return
        end
        if b.phase == "Positioning" and b.animationRemaining <= 0 then
            if not triedPositioning then
                triedPositioning = true
                battleMenus:showPositioning()
            end
            local placementState = b.positioned and 1 or 0
            if battleMenus.positioning and lastPlacementState ~= placementState then
                lastPlacementState = placementState
                battleMenus:setPlacementState(placementState)
            end
        else
            battleMenus:hidePositioning()
            triedPositioning = false
            lastPlacementState = nil
        end
        if
            b.phase == "Fighting"
            and b.swap
            and b.needReady
            and b.animationRemaining <= 0
            and not b.pendingSwap
        then
            if triedSwapSync ~= b.sync then
                triedSwapSync = b.sync
                if battleMenus:showSwap() then
                    controls.Visible = false
                end
            end
        elseif battleMenus.swap then
            battleMenus:hideSwap()
            controls.Visible = true
        elseif b.phase == "Fighting" then
            controls.Visible = true
        end
        if retreatDialog and b.phase == "Over" then
            dismissRetreat()
        end
        if b.phase == "Over" and b.animationRemaining <= 0 and not triedResult then
            triedResult = true
            sfx:play(
                b.lastResult and b.lastResult.winner and "audio/sfx/crowd_yay.wav"
                    or "audio/sfx/curtain.wav"
            )
            local result = b.lastResult or {}
            local grants = table.clone(result.plunder_materials or {})
            if (result.gold_reward or 0) > 0 then
                grants["4"] = (grants["4"] or 0) + result.gold_reward
            end
            if next(grants) and result.winner then
                RewardsView.open(
                    frame,
                    resources,
                    catalogue,
                    grants,
                    function() end,
                    result.forfeit and "Enemy surrendered! Salvage" or "Victory! Battle salvage",
                    function()
                        return b:plunder()
                    end
                )
                controls.Visible = false
            elseif battleMenus:showResult() then
                controls.Visible = false
            end
        end
        if b.phase == "Over" and b.animationRemaining > 0 then
            title.Visible = false
        end
        if b.phase == "Over" and b.lastResult and b.lastResult.winner ~= nil then
            title.Text = b.lastResult.forfeit and "Enemy surrendered!"
                or b.lastResult.draw and "Draw"
                or (b.lastResult.winner and "Victory" or "Defeat")
            if (b.lastResult.gold_reward or 0) > 0 then
                title.Text ..= "  +" .. b.lastResult.gold_reward .. " gold"
            end
            local totalPlunder = 0
            for _, amount in b.lastResult.plunder_materials or {} do
                totalPlunder += amount
            end
            if totalPlunder > 0 then
                title.Text ..= "  +" .. totalPlunder .. " materials"
            end
        else
            title.Text = (
                b.boss and "Boss Battle"
                or b.snapshot and "Ghost Battle"
                or b.whole and "Fleet Battle"
                or b.phase
            )
                .. "  |  "
                .. (b.attacker and "Attacker" or "Defender")
        end
        local enemy = gameClient.opponent
        ownMeter(
            selectedBP(gameClient.player, b.ownRaft, b.whole),
            gameClient.player.playerName,
            b.whole and "fleet" or b.ownRaft,
            gameClient.player.vip
        )
        enemyMeter(
            selectedBP(enemy, b.enemyRaft, b.whole),
            enemy
                and (
                    (b.boss and "BOSS: " or "")
                    .. enemy.playerName
                    .. (b.snapshot and " (Ghost)" or "")
                ),
            b.whole and "fleet" or b.enemyRaft,
            enemy and enemy.vip
        )
        title.Visible = (b.phase == "Over" and b.animationRemaining <= 0) or b.phase == "Desynced"
        local waiting = gameClient.liveBattle
            and (b.pending == "gs_battle_attack" or b.pending == "gs_battle_defend")
        local autoWaiting = b.autoAttack
            and b.autoWait > 0
            and b.animationRemaining <= 0
            and b.phase == "Fighting"
            and not waiting
        info.Visible = b.message ~= "" or waiting or autoWaiting
        if divider then
            divider.gui.Visible = b.phase == "Fighting"
                or (b.phase == "Over" and b.animationRemaining > 0)
        end
        if b.phase == "Fighting" and enemy and not introShown then
            introShown = true
            introUntil = os.clock() + 1.8
            intro = Widgets.frame(
                frame,
                "BattleIntroduction",
                0,
                115,
                640,
                156,
                Color3.new(0, 0, 0),
                370
            )
            intro.BackgroundTransparency = 0.28
            nativeSprite(intro, resources, "rp_rank_001", 100, -35, 125, 125, 375)
            nativeSprite(intro, resources, "rp_rank_002", 415, -35, 125, 125, 375)
            nativeSprite(intro, resources, "battle_vs", 282, 45, 75, 45, 376)
            nativeText(
                intro,
                resources,
                "OwnCaptain",
                gameClient.player.playerName,
                38,
                90,
                245,
                54,
                378
            )
            nativeText(intro, resources, "EnemyCaptain", enemy.playerName, 357, 90, 245, 54, 378)
        end
        if intro and os.clock() >= introUntil then
            intro:Destroy()
            intro = nil
        end
        info.Text = autoWaiting and string.format("Next auto roll in %.1fs", b.autoWait)
            or waiting and "Waiting for the other pirate to roll..."
            or b.message ~= "" and b.message
            or string.format(
                "%s: %d BP  |  %s: %d BP",
                gameClient.player.playerName,
                selectedBP(gameClient.player, b.ownRaft, b.whole),
                enemy and enemy.playerName or "Opponent",
                selectedBP(enemy, b.enemyRaft, b.whole)
            )
        local key = b.phase
            .. ":"
            .. tostring(b.positioned)
            .. ":"
            .. tostring(b.needReady)
            .. ":"
            .. tostring(b.swap)
            .. ":"
            .. tostring(b.attacker)
            .. ":"
            .. tostring(b.animationRemaining > 0)
            .. ":"
            .. tostring(b.pendingSwap ~= nil)
            .. ":"
            .. tostring(b.waitingRetaliation)
            .. ":"
            .. tostring(b.autoAttack)
            .. ":"
            .. tostring(gameClient.opponent ~= nil)
        if key ~= phaseKey and not b.pending then
            phaseKey = key
            rebuild()
        end
        local ownIds, enemyIds = ids(gameClient.player), ids(enemy)
        local selecting = b.phase == "Positioning" and b.animationRemaining <= 0
        local ownId = selecting and ownIds[ownIndex] or b.ownRaft or ownIds[ownIndex]
        local enemyId = selecting and enemyIds[enemyIndex] or b.enemyRaft or enemyIds[enemyIndex]
        local sceneKey = tostring(ownId)
            .. ":"
            .. tostring(enemyId)
            .. ":"
            .. tostring(b.resultSequence)
            .. ":"
            .. b.phase
            .. tostring(selecting)
        if sceneKey ~= lastSceneKey and b.animationRemaining <= 0 then
            lastSceneKey = sceneKey
            if b.phase == "Positioning" and b.animationRemaining <= 0 then
                ownScene.root.Visible = false
                enemyScene.root.Visible = false
            else
                ownScene:show(gameClient.player, ownId, b.whole)
                enemyScene:show(enemy, enemyId, b.whole)
            end
        end
        if b.resultSequence > lastResultSequence and b.animationRemaining <= revealRemaining then
            lastResultSequence = b.resultSequence
            ownScene:showDamage(b.ownDamage)
            enemyScene:showDamage(b.enemyDamage)
            local row = b.rolls[1] or {}
            local attackerHit, defenderHit = false, false
            for _, die in b.rolls do
                attackerHit = attackerHit or die.attack_roll > die.defense_roll
                defenderHit = defenderHit or die.defense_roll > die.attack_roll
            end
            local ownHit = (b.resultAttacker and attackerHit)
                or (not b.resultAttacker and defenderHit)
            local enemyHit = (b.resultAttacker and defenderHit)
                or (not b.resultAttacker and attackerHit)
            if ownHit then
                ownScene:fire(
                    b.resultAttacker and row.attack_component_id or row.defend_component_id
                )
            end
            if enemyHit then
                enemyScene:fire(
                    b.resultAttacker and row.defend_component_id or row.attack_component_id
                )
            end
            if ownHit or enemyHit then
                sfx:play("audio/sfx/explosion_02.wav", false, 0.7)
            end
        end
        if not autoTask and not intro and not retreatDialog then
            local maximum = diceLimit()
            local action, amount = b:nextAutoAction(maximum)
            if action then
                autoTask = true
                task.defer(function()
                    if not closed and not retreatDialog then
                        local currentAction, currentAmount = b:nextAutoAction(maximum)
                        if currentAction == action then
                            local accepted
                            if action == "ready" then
                                accepted = b:ready(false)
                            else
                                accepted = b:dice(currentAmount)
                            end
                            if not accepted then
                                b:setAutoAttack(false)
                            end
                        end
                    end
                    autoTask = false
                end)
            end
        end
        if b.animationRemaining <= 0 then
            if next(animations) then
                clearDice()
            end
            return
        end
        local elapsed = PLAYBACK_SECONDS - b.animationRemaining
        for i, row in ipairs(b.rolls) do
            for side = 0, 1 do
                local attack = side == 0
                if
                    (attack and row.attack_active == false)
                    or (not attack and row.defense_active == false)
                then
                    continue
                end
                local own = attack == b.resultAttacker
                local value = attack and row.attack_roll or row.defense_roll
                local win = elapsed >= ROLL_SECONDS
                    and (
                        attack and row.attack_roll > row.defense_roll
                        or (not attack and row.defense_roll > row.attack_roll)
                    )
                local name = "dice_"
                    .. (own and "green" or "red")
                    .. (win and "_win00" or "_roll00")
                    .. value
                local total = attack and b.rolls[1].attack_count or b.rolls[1].defend_count
                total = total or #b.rolls
                local columns = math.min(4, total)
                local rowCount = math.min(columns, total - math.floor((i - 1) / 4) * 4)
                local px = (own and 160 or 480) + ((i - 1) % 4 - (rowCount - 1) / 2) * 50
                local py = 94 + math.floor((i - 1) / 4) * 48
                local k = i .. ":" .. side
                local a = animations[k]
                if not a or a.name ~= name then
                    if a then
                        if a.anim then
                            a.anim:destroy()
                        end
                        a.label:Destroy()
                    end
                    a = {
                        name = name,
                        label = Widgets.text(
                            results,
                            "Die",
                            tostring(value),
                            px - 18,
                            py - 18,
                            36,
                            36,
                            345
                        ),
                    }
                    animations[k] = a
                    local comp = group and group[name]
                    if comp then
                        a.anim = Hydra.AEAnim.new(results, resources, comp, group)
                        a.anim.origin = Vector2.new(px - comp.width * 0.3, py - comp.height * 0.3)
                        a.anim.scale = 0.6
                        a.anim.z = 345
                    end
                end
                local visible = false
                if a.anim then
                    a.anim:seek(
                        math.clamp(
                            win and elapsed - ROLL_SECONDS or elapsed,
                            0,
                            math.max(0, a.anim.comp.duration - 0.0001)
                        )
                    )
                    for _, sprite in ipairs(a.anim.sprites) do
                        if sprite.gui.Visible then
                            visible = true
                            break
                        end
                    end
                end
                a.label.Text = tostring(
                    elapsed < ROLL_SECONDS and (math.floor(elapsed * 16 + i + side) % 6 + 1)
                        or value
                )
                a.label.Visible = not visible
            end
        end
    end)
    return { close = close }
end
return BattleView
