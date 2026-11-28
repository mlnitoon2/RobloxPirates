local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hydra = require(ReplicatedStorage.Hydra)
local NativeTuning = require(ReplicatedStorage.StaticData.tuning)
local Widgets = require(script.Parent.Widgets)
local BattleRafts = require(script.Parent.BattleRafts)
local BattlePlacementView = require(script.Parent.BattlePlacementView)
local BattleMenus = require(script.Parent.BattleMenus)
local DiceSlider = require(script.Parent.DiceSlider)
local BattleView = {}

local MENU_SHEET = "xml_resources/rp_menu.xml"

local function makeMeter(parent, resources, x, color)
    local base = Hydra.Sprite.new(parent, resources)
    local fill = Hydra.Sprite.new(parent, resources)
    local baseCell = resources:cell(MENU_SHEET, "battle_healthbar_base")
    local fillCell = resources:cell(MENU_SHEET, "battle_healthbar_" .. color)
    if base:setCell(baseCell) then
        base:pose(x, 3, 1, 1, 0, 1, 241)
    end
    local label = Widgets.text(parent, "BattlePoints", "", x, 4, 147, 19, 246)
    local maximum = 1
    local lastValue
    return function(value)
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
            fill:pose(x + 5, 26, 1, 1, 0, 1, 242)
        end
    end
end

local function ids(p)
    local result = {}
    for id, r in pairs(p and p.rafts or {}) do
        if r.state == 0 and r.bp > 0 then
            table.insert(result, id)
        end
    end
    table.sort(result)
    return result
end

function BattleView.open(parent, resources, gameClient, catalogue, onClose)
    local b = gameClient.battle
    local function diceLimit()
        local cap = b.attacker and NativeTuning.BATTLE_MAX_ATTACK_DICE
            or NativeTuning.BATTLE_MAX_DEFEND_DICE
        return math.max(1, math.min(math.floor(gameClient.player:currentBP() / 2), cap, 8))
    end
    local frame = Widgets.frame(parent, "Battle", 0, 0, 640, 400, Color3.fromRGB(36, 133, 168), 200)
    local battleMenus = BattleMenus.new(frame, resources, b)
    local triedResult = false
    local triedSwapSync
    local triedPositioning = false
    local lastPlacementState
    local title = Widgets.text(frame, "Heading", "", 0, 5, 640, 34, 240)
    local info = Widgets.text(frame, "Info", "", 0, 39, 640, 28, 240)
    local ownMeter = makeMeter(frame, resources, 5, "green")
    local enemyMeter = makeMeter(frame, resources, 488, "red")
    local ownScene = BattleRafts.new(frame, resources, catalogue, 153)
    local enemyScene = BattleRafts.new(frame, resources, catalogue, 487)
    local lastSceneKey = ""
    local lastResultSequence = 0
    local controls = Widgets.frame(frame, "Controls", 0, 240, 640, 160, nil, 240)
    local results = Widgets.frame(frame, "Dice", 0, 0, 640, 230, nil, 210)
    local group = (resources.data.animations or {})["xml_bin/anim_dice.bin"]
    local animations = {}
    local phaseKey = ""
    local count, ownIndex, enemyIndex = 1, 1, 1
    local weaponId, targetId = 0, 0
    local x, y = gameClient.liveBattle and 1 or 0, 0
    local placementView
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
    local function rebuild()
        controls:ClearAllChildren()
        if placementView then
            placementView:destroy()
            placementView = nil
        end
        local function button(name, text, x0, y0, w, fn)
            return Widgets.button(controls, name, text, x0, y0, w, 36, fn)
        end
        if b.phase == "Encounter" then
            button("Attack", "Attack", 155, 55, 150, function()
                b:encounterResponse(true)
            end)
            button("Decline", "Decline", 335, 55, 150, function()
                b:encounterResponse(false)
            end)
        elseif b.phase == "Positioning" and b.animationRemaining > 0 then
            Widgets.text(controls, "Playback", "Resolving battle...", 0, 25, 640, 50, 240)
        elseif b.phase == "Positioning" and b.attacker and not b.positioned then
            local label = Widgets.text(controls, "Position", "", 0, 0, 640, 28, 240)
            local valid = true
            if gameClient.liveBattle and gameClient.opponent then
                placementView = BattlePlacementView.new(frame)
            end
            local function refresh()
                if placementView then
                    valid = placementView:show(gameClient.player, gameClient.opponent, x, y)
                end
                label.Text =
                    string.format("Attack position: %d, %d%s", x, y, valid and "" or " • Invalid")
            end
            refresh()
            for i, d in ipairs({
                { -1, 0, "Left" },
                { 1, 0, "Right" },
                { 0, -1, "Up" },
                {
                    0,
                    1,
                    "Down",
                },
            }) do
                button(d[3], d[3], 20 + (i - 1) * 100, 38, 94, function()
                    x = math.clamp(x + d[1], -12, 12)
                    y = math.clamp(y + d[2], -12, 12)
                    refresh()
                end)
            end
            button("Confirm", "Confirm", 430, 38, 185, function()
                if valid then
                    b:position(x, y)
                end
            end)
        elseif b.phase == "Positioning" and gameClient.liveBattle and not b.attacker then
            Widgets.text(
                controls,
                "Waiting",
                "Waiting for attacker to select rafts",
                20,
                30,
                600,
                50,
                240
            )
        elseif b.phase == "Positioning" then
            local own, enemy = ids(gameClient.player), ids(gameClient.opponent)
            local label = Widgets.text(controls, "Selection", "", 0, 0, 640, 28, 240)
            local function refresh()
                ownIndex = math.clamp(ownIndex, 1, math.max(1, #own))
                enemyIndex = math.clamp(enemyIndex, 1, math.max(1, #enemy))
                label.Text = "Own raft: "
                    .. tostring(own[ownIndex] or "None")
                    .. "  |  Enemy raft: "
                    .. tostring(enemy[enemyIndex] or "None")
            end
            refresh()
            button("Own", "Next own raft", 12, 35, 285, function()
                if #own > 0 then
                    ownIndex = ownIndex % #own + 1
                    refresh()
                end
            end)
            button("Enemy", "Next enemy raft", 343, 35, 285, function()
                if #enemy > 0 then
                    enemyIndex = enemyIndex % #enemy + 1
                    refresh()
                end
            end)
            button("Select", "Select rafts", 210, 80, 220, function()
                if own[ownIndex] and enemy[enemyIndex] then
                    b:selectRafts(own[ownIndex], enemy[enemyIndex])
                end
            end)
        elseif b.phase == "Fighting" then
            if b.animationRemaining > 0 or b.pendingSwap then
                Widgets.text(controls, "Playback", "Resolving battle...", 0, 25, 640, 50, 240)
            elseif b.waitingRetaliation then
                Widgets.text(
                    controls,
                    "Retaliation",
                    "Waiting for opponent's decision...",
                    0,
                    25,
                    640,
                    50,
                    240
                )
            elseif b.needReady then
                button("Ready", b.swap and "Confirm stance" or "Ready", 210, 55, 220, function()
                    b:ready(b.swap)
                end)
                if b.swap then
                    button("DeclineStance", "Retreat", 440, 55, 150, function()
                        b:retreat()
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
                end)
                if not slider then
                    for i = 1, maxDice do
                        button("Dice" .. i, tostring(i), 16 + (i - 1) * 76, 35, 70, function()
                            count = i
                            label.Text = "Dice: " .. count
                        end)
                    end
                end
                if gameClient.liveBattle then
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
                            77,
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
                    button("Roll", b.attacker and "Attack" or "Defend", 405, 77, 225, function()
                        b:dice(count, weaponId, targetId)
                    end)
                else
                    button("Roll", b.attacker and "Attack" or "Defend", 210, 80, 220, function()
                        b:dice(count)
                    end)
                end
            end
        elseif b.phase == "Over" then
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
                b.autoAttack and "Cancel auto" or (b.attacker and "Auto attack" or "Auto defend"),
                5,
                120,
                150,
                function()
                    b:setAutoAttack(not b.autoAttack)
                    phaseKey = nil
                end
            )
        end
        if b.phase == "Fighting" or b.phase == "Positioning" or b.phase == "Desynced" then
            button("Retreat", "Retreat", 535, 120, 98, function()
                b:retreat()
            end)
        end
    end
    connection = RunService.PreRender:Connect(function(dt)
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
        if b.phase == "Over" and b.animationRemaining <= 0 and not triedResult then
            triedResult = true
            if battleMenus:showResult() then
                controls.Visible = false
            end
        end
        if b.phase == "Over" and b.lastResult and b.lastResult.winner ~= nil then
            title.Text = b.lastResult.draw and "Draw"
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
            title.Text = b.phase .. "  |  " .. (b.attacker and "Attacker" or "Defender")
        end
        local enemy = gameClient.opponent
        ownMeter(gameClient.player:currentBP())
        enemyMeter(enemy and enemy:currentBP() or 0)
        info.Text = b.message ~= "" and b.message
            or string.format(
                "%s: %d BP  |  %s: %d BP",
                gameClient.player.playerName,
                gameClient.player:currentBP(),
                enemy and enemy.playerName or "Opponent",
                enemy and enemy:currentBP() or 0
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
            .. tostring(b.pending)
        if key ~= phaseKey then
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
        if sceneKey ~= lastSceneKey then
            lastSceneKey = sceneKey
            ownScene:show(gameClient.player, ownId)
            enemyScene:show(enemy, enemyId)
        end
        if b.resultSequence > lastResultSequence then
            lastResultSequence = b.resultSequence
            ownScene:showDamage(b.ownDamage)
            enemyScene:showDamage(b.enemyDamage)
            local row = b.rolls[1] or {}
            if gameClient.liveBattle then
                ownScene:fire(
                    b.resultAttacker and row.attack_component_id or row.defend_component_id
                )
                enemyScene:fire(
                    b.resultAttacker and row.defend_component_id or row.attack_component_id
                )
            else
                ownScene:fire()
                enemyScene:fire()
            end
        end
        if not autoTask then
            local maximum = diceLimit()
            local action, amount = b:nextAutoAction(maximum)
            if action then
                autoTask = true
                task.defer(function()
                    if not closed then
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
        local elapsed = 2.5 - b.animationRemaining
        for i, row in ipairs(b.rolls) do
            for side = 0, 1 do
                local attack = side == 0
                local own = attack == b.resultAttacker
                local value = attack and row.attack_roll or row.defense_roll
                local win = elapsed >= 1.25
                    and (
                        attack and row.attack_roll > row.defense_roll
                        or (not attack and row.defense_roll > row.attack_roll)
                    )
                local name = "dice_"
                    .. (own and "green" or "red")
                    .. (win and "_win00" or "_roll00")
                    .. value
                local px = (own and 100 or 420) + (i - 1) % 4 * 45
                local py = 92 + math.floor((i - 1) / 4) * 40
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
                        math.clamp(win and elapsed - 1.25 or elapsed, 0, a.anim.comp.duration)
                    )
                    for _, sprite in ipairs(a.anim.sprites) do
                        if sprite.gui.Visible then
                            visible = true
                            break
                        end
                    end
                end
                a.label.Visible = not visible
            end
        end
    end)
    return { close = close }
end
return BattleView
