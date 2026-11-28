local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local DivingGame = require(script.Parent.DivingGame)
local Widgets = require(script.Parent.Widgets)
local DiveView = {}
local sheet = "xml_resources/rp_diving.xml"

function DiveView.open(root, canvas, resources, onClose, duration, seed)
    local sim = DivingGame.new(seed, duration)
    local trace, accumulator = {}, 0
    local layer = Widgets.frame(root, "Dive", 0, 0, 640, 400, nil, 200)
    local shade = Hydra.Sprite.new(layer, resources)
    shade:setCell(resources:raw("gfx/menu/menu_overlay.png"))
    shade.gui.Visible = false
    local panel = Widgets.frame(layer, "Water", 219, 29, 202, 248, Color3.fromRGB(20, 87, 117), 201)
    panel.ClipsDescendants = true
    local sound = Hydra.SoundEngine.new(resources)
    local swim = sound:play("audio/sfx/diving_game_swim.wav", true, 0.35)
    local sprites = {}
    local anim
    local lastGears = 0
    local ended = false
    local explosion
    local explosionTime = 0
    local animationTime = 0
    local pointer
    local function art(name, parent)
        local s = Hydra.Sprite.new(parent, resources)
        s:setCell(resources:cell(sheet, name))
        return s
    end
    local function centered(s, x, y, z)
        if not s.cell then
            return
        end
        s:pose(x - (s.cell.ow or s.cell.w) / 2, y - (s.cell.oh or s.cell.h) / 2, 1, 1, 0, 1, z)
    end
    local bg = art("diving_bg", layer)
    bg:pose(210, 22, 1, 1, 0, 1, 201)
    local robot = art("rp_diving_robot_001", panel)
    local source = (resources.data.animations or {})["xml_bin/anim_diving_robot.bin"]
    local robotGroup = {}
    if source then
        for _, name in ipairs({ "idle", "moving", "end" }) do
            local c = source[name]
            if c and c.layers then
                local clone = table.clone(c)
                clone.layers = {}
                for _, l in ipairs(c.layers) do
                    if l.name ~= "rope" then
                        table.insert(clone.layers, l)
                    end
                end
                robotGroup[name] = clone
            end
        end
    end
    if robotGroup.idle then
        anim = Hydra.AEAnim.new(panel, resources, robotGroup.idle, robotGroup)
        anim.z = 215
    end
    local scrolls = {}
    for j = 3, 1, -1 do
        local speed = j == 3 and 0.25 or j == 2 and 0.5 or 1
        for n = 1, 4 do
            local s = art(string.format("diving_layer00%d_0%d", j, (n - 1) % 2 + 1), panel)
            -- Sample the interior rows instead of the compressed atlas edge.
            -- Keep 128 logical pixels per strip so the alternating tiles stay aligned.
            if s.cell and s.cell.h == 128 then
                local inner = table.clone(s.cell)
                inner.y += 1
                inner.h -= 2
                inner.oy = 0
                inner.oh = 126
                s:setCell(inner)
            end
            table.insert(
                scrolls,
                { sprite = s, factor = speed, offset = (n - 1) * 128, z = 202 + 3 - j }
            )
        end
    end
    for _, name in ipairs({
        "diving_frame_top",
        "diving_frame_bottom",
        "diving_frame_left",
        "diving_frame_right",
    }) do
        local s = art(name, layer)
        s:pose(210, 22, 1, 1, 0, 1, 230)
    end
    local robotFallback = Widgets.text(panel, "Robot", "DIVER", 70, 95, 64, 40, 215)
    local rope = Widgets.frame(panel, "Rope", 100, 0, 2, 115, Color3.fromRGB(194, 175, 136), 205)
    local ropeLayer = Widgets.frame(panel, "RopeArt", 0, 0, 202, 115, nil, 205)
    ropeLayer.ClipsDescendants = true
    local ropeCell = resources:cell(sheet, "diving_rope")
    local ropeSprites = {}
    if ropeCell and ropeCell.h > 0 then
        ropeCell = table.clone(ropeCell)
        ropeCell.ox, ropeCell.oy = 0, 0
        ropeCell.ow, ropeCell.oh = ropeCell.w, ropeCell.h
        for _ = 1, math.ceil(115 / ropeCell.h) do
            local sprite = Hydra.Sprite.new(ropeLayer, resources)
            sprite:setCell(ropeCell)
            table.insert(ropeSprites, sprite)
        end
    end
    local function counter(name, x, y, w, h)
        local font = resources.data.fonts.rp_font_title or resources.data.fonts.blue_highway
        local bitmap = Hydra.BitmapFont.new(layer, resources, font)
        bitmap.root.Name = name
        bitmap.root.Position = UDim2.fromOffset(x, y)
        bitmap.root.Size = UDim2.fromOffset(w, h)
        local previous
        return function(text)
            if text == previous then
                return
            end
            previous = text
            bitmap:draw(text, w, h, 1.15, false, true, "CENTER", Color3.new(1, 1, 1), 240, 1, true)
        end
    end
    local gear = counter("GearCount", 295, 28, 68, 21)
    local time = counter("Time", 270, 282, 100, 24)
    local finishText = counter("Finish", 225, 316, 190, 25)
    local visuals = {}
    local connections = {}
    local closed = false
    local function close()
        if closed then
            return
        end
        closed = true
        for _, c in ipairs(connections) do
            c:Disconnect()
        end
        if anim then
            anim:destroy()
        end
        sound:destroy()
        layer:Destroy()
        onClose(sim.gears, table.concat(trace))
    end
    -- Native DivingGame::Render positions/scales from the original library.
    local left, right = art("diving_arrow", layer), art("diving_arrow", layer)
    left:pose(253, 282, -1, 1, 0, 1, 240)
    right:pose(387, 282, 1, 1, 0, 1, 240)
    local exit = Hydra.Sprite.new(layer, resources)
    local exitCell = resources:cell("xml_resources/rp_menu.xml", "btn_return")
    if exit:setCell(exitCell) then
        exit:pose(197, 12, 0.65, 0.65, 0, 1, 245)
    end
    local exitHit = Widgets.button(layer, "Exit", "", 204, 20, 32, 32, function()
        sim:SaveYourself()
        sim:ConfirmDiveFinish()
        task.defer(close)
    end)
    exitHit.BackgroundTransparency = 1
    exitHit.ZIndex = 250
    local function pointerPoint(input)
        local p = canvas:point(input.Position)
        -- Original arrows sit inside the bottom bezel. Translate only their
        -- touch zones to the simulation's legacy virtual control row.
        if p.Y >= 280 and p.Y <= 309 and (p.X < 265 or p.X > 375) then
            return p.X, 350
        end
        return p.X, p.Y
    end
    table.insert(
        connections,
        UserInputService.InputBegan:Connect(function(input, processed)
            local kind = input.UserInputType
            if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
                if pointer then
                    return
                end
                local x, y = pointerPoint(input)
                if sim.finished or (x >= 210 and x <= 430 and y >= 22 and y <= 390) then
                    pointer = input
                    sim:touchDown(x, y)
                end
            elseif
                not processed
                and sim.finished
                and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space)
            then
                sim:ConfirmDiveFinish()
                task.defer(close)
            elseif not processed and not sim.finished then
                if input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.A then
                    sim.direction = -1
                elseif input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.D then
                    sim.direction = 1
                end
            end
        end)
    )
    table.insert(
        connections,
        UserInputService.InputChanged:Connect(function(input)
            if
                pointer
                and (
                    input == pointer
                    or (
                        pointer.UserInputType == Enum.UserInputType.MouseButton1
                        and input.UserInputType == Enum.UserInputType.MouseMovement
                    )
                )
            then
                sim:touchDrag(pointerPoint(input))
            end
        end)
    )
    table.insert(
        connections,
        UserInputService.InputEnded:Connect(function(input)
            if pointer == input then
                pointer = nil
                if input.UserInputState == Enum.UserInputState.Cancel then
                    sim:touchCancel()
                else
                    sim:touchUp(pointerPoint(input))
                    if sim.confirmed then
                        -- Destruction outside the input/render callbacks avoids
                        -- tearing down the active animation during a frame.
                        task.defer(close)
                    end
                end
            elseif
                input.KeyCode == Enum.KeyCode.Left
                or input.KeyCode == Enum.KeyCode.Right
                or input.KeyCode == Enum.KeyCode.A
                or input.KeyCode == Enum.KeyCode.D
            then
                sim.direction = 0
            end
        end)
    )
    table.insert(
        connections,
        UserInputService.WindowFocusReleased:Connect(function()
            pointer = nil
            sim:touchCancel()
        end)
    )
    table.insert(
        connections,
        RunService.RenderStepped:Connect(function(dt)
            if closed then
                return
            end
            accumulator += math.min(dt, 0.25)
            while accumulator >= DivingGame.STEP and not sim.finished do
                accumulator -= DivingGame.STEP
                table.insert(trace, sim:recordStep())
            end
            if sim.mineHit and not explosion then
                explosion = art("diving_explosion001", panel)
                sound:play("audio/sfx/explosion_underwater.wav")
                if anim then
                    anim:destroy()
                    anim = nil
                end
                robot.gui.Visible = false
                robotFallback.Visible = false
            end
            if explosion then
                explosionTime += math.min(dt, 0.1)
                local index = math.floor(explosionTime * 14) + 1
                if index <= 7 then
                    explosion:setCell(
                        resources:cell(sheet, string.format("diving_explosion%03d", index))
                    )
                    centered(explosion, sim.mineHit.x - 219, sim.mineHit.y - 29, 229)
                else
                    explosion.gui.Visible = false
                end
            end
            for _, entry in ipairs(scrolls) do
                entry.offset = (
                    entry.offset
                    - sim.speed * entry.factor * (sim.finished and 0 or math.min(dt, 0.1))
                ) % 512
                -- A subpixel overlap avoids bilinear seams between strips.
                entry.sprite:pose(-9, entry.offset - 128, 1, 129 / 126, 0, 1, entry.z)
            end
            local animated = false
            if anim then
                local name = sim.finished and "end"
                    or (math.abs(sim.targetX - sim.x) > 1 or sim.direction ~= 0) and "moving"
                    or "idle"
                if anim.comp.name ~= name and robotGroup[name] then
                    -- The end composition is a single frame. Recreate once
                    -- instead of changing the active render state in place.
                    anim:destroy()
                    anim = Hydra.AEAnim.new(panel, resources, robotGroup[name], robotGroup)
                    anim.z = 215
                    animationTime = 0
                else
                    animationTime += math.min(dt, 0.1)
                end
                anim.origin = Vector2.new(
                    sim.x - 219 - anim.comp.width / 2,
                    sim.y - 29 - anim.comp.height / 2
                )
                local duration = anim.comp.duration
                local time = duration > 0
                        and (sim.finished and math.min(animationTime, duration) or animationTime % duration)
                    or 0
                anim:seek(time)
                for _, s in anim.sprites do
                    if s.gui.Visible then
                        animated = true
                        break
                    end
                end
            end
            if not sim.mineHit then
                centered(robot, sim.x - 219, sim.y - 29, 215)
            end
            if animated or sim.mineHit then
                robot.gui.Visible = false
            end
            robotFallback.Visible = not sim.mineHit and not animated and not robot.gui.Visible
            if sim.gears > lastGears then
                lastGears = sim.gears
                sound:play("audio/sfx/diving_game_collect.wav")
            end
            if sim.finished and not ended then
                ended = true
                if swim then
                    sound:stop(swim)
                    swim = nil
                end
                sound:play("audio/sfx/diving_game_end.wav")
            end
            robotFallback.Position = UDim2.fromOffset(sim.x - 219 - 32, sim.y - 29 - 20)
            rope.Position = UDim2.fromOffset(sim.x - 219 + 3, 0)
            local hasRope = false
            for index, sprite in ropeSprites do
                sprite:pose(
                    sim.x - 219 + 3 - ropeCell.w / 2,
                    (index - 1) * ropeCell.h,
                    1,
                    1,
                    0,
                    1,
                    205
                )
                hasRope = hasRope or sprite.gui.Visible
            end
            rope.Visible = not hasRope
            for item, v in pairs(visuals) do
                if not table.find(sim.items, item) then
                    v.sprite:destroy()
                    v.fallback:Destroy()
                    visuals[item] = nil
                end
            end
            for _, item in ipairs(sim.items) do
                local v = visuals[item]
                if not v then
                    local s = art(item.kind == "Mine" and "diving_mine" or "diving_gear", panel)
                    local fallback = Widgets.text(
                        panel,
                        item.kind,
                        item.kind == "Mine" and "MINE" or "⚙",
                        0,
                        0,
                        42,
                        32,
                        214
                    )
                    v = { sprite = s, fallback = fallback }
                    visuals[item] = v
                end
                centered(v.sprite, item.x - 219, item.y - 29, 214)
                v.fallback.Visible = not v.sprite.gui.Visible
                v.fallback.Position = UDim2.fromOffset(item.x - 219 - 21, item.y - 29 - 16)
            end
            gear(string.format("%04d", sim.gears))
            left:setCell(
                resources:cell(sheet, sim.direction == -1 and "diving_arrow_over" or "diving_arrow")
            )
            right:setCell(
                resources:cell(sheet, sim.direction == 1 and "diving_arrow_over" or "diving_arrow")
            )
            left:pose(253, 282, -1, 1, 0, 1, 240)
            right:pose(387, 282, 1, 1, 0, 1, 240)
            local seconds = math.max(0, math.ceil(sim.remaining))
            time(
                string.format(
                    "%02d:%02d:%02d",
                    math.floor(seconds / 3600),
                    math.floor(seconds / 60) % 60,
                    seconds % 60
                )
            )
            if sim.finished then
                left.gui.Visible = false
                right.gui.Visible = false
                finishText("Tap to return")
                -- Unlike active diving, completion accepts taps anywhere in
                -- the modal, including the original confirmation gear.
            end
        end)
    )
    return { close = close }
end
return DiveView
