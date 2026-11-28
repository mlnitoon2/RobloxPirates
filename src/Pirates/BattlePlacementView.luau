local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local UserInputService = game:GetService("UserInputService")

local Widgets = require(script.Parent.Widgets)
local BattlePlacementView = {}
BattlePlacementView.__index = BattlePlacementView
local SHEET = "xml_resources/rp_menu.xml"

function BattlePlacementView.new(parent, resources, onMove, onPick)
    local root = Widgets.frame(parent, "FleetPlacement", 0, 75, 640, 250, nil, 205)
    root.ClipsDescendants = true
    local art = Widgets.frame(root, "FleetArt", 0, 0, 640, 250, nil, 206)
    local touch = Instance.new("TextButton")
    touch.Text = ""
    touch.BackgroundTransparency = 1
    touch.Size = UDim2.fromScale(1, 1)
    touch.ZIndex = 290
    touch.Parent = root
    local self = setmetatable({
        root = root,
        art = art,
        resources = resources,
        connections = {},
        onMove = onMove,
        onPick = onPick,
        cells = {},
    }, BattlePlacementView)
    local pointer, start, ox, oy, step
    local function localPoint(input)
        local s = math.max(0.001, root.AbsoluteSize.X / 640)
        return (Vector2.new(input.Position.X, input.Position.Y) - root.AbsolutePosition) / s
    end
    touch.InputBegan:Connect(function(input)
        if
            input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
        then
            pointer = input
            start = localPoint(input)
            ox, oy = self.x or 0, self.y or 0
            step = self.step or 90
        end
    end)
    table.insert(
        self.connections,
        UserInputService.InputChanged:Connect(function(input)
            if
                pointer
                and self.onMove
                and (
                    input == pointer
                    or pointer.UserInputType == Enum.UserInputType.MouseButton1
                        and input.UserInputType == Enum.UserInputType.MouseMovement
                )
            then
                local delta = localPoint(input) - start
                self.onMove(
                    math.clamp(ox + math.round(delta.X / step + delta.Y * 2 / step), -12, 12),
                    math.clamp(oy + math.round(-delta.X / step + delta.Y * 2 / step), -12, 12)
                )
            end
        end)
    )
    table.insert(
        self.connections,
        UserInputService.InputEnded:Connect(function(input)
            if input ~= pointer then
                return
            end
            pointer = nil
            if self.onPick and (localPoint(input) - start).Magnitude < 8 then
                local pos = localPoint(input)
                for i = #self.cells, 1, -1 do
                    local c = self.cells[i]
                    local d = pos - c.point
                    if
                        math.abs(d.X) / (self.step / 2) + math.abs(d.Y) / (self.step / 4) <= 1
                        and c.fighter
                    then
                        self.onPick(c.side, c.id)
                        break
                    end
                end
            end
        end)
    )
    return self
end

local function sprite(self, name, x, y, w, h, z)
    local cell = self.resources:cell(SHEET, name)
    if not cell then
        return
    end
    local s = Hydra.Sprite.new(self.art, self.resources)
    s:setCell(cell)
    s:pose(x - w / 2, y - h / 2, w / (cell.ow or cell.w), h / (cell.oh or cell.h), 0, 1, z)
end

function BattlePlacementView:show(own, enemy, x, y, selectedOwn, selectedEnemy)
    if not own or not enemy then
        return false
    end
    self.x, self.y = x, y
    local cells = {}
    local minU, minV, maxU, maxV = math.huge, math.huge, -math.huge, -math.huge
    for side, player in { own, enemy } do
        for id, raft in player.rafts do
            local cx, cy =
                (raft.x or 0) + (side == 1 and x or 0), (raft.y or 0) + (side == 1 and y or 0)
            local bp = raft.bp
            local armed = false
            for _, p in raft.components do
                if p.state == 0 then
                    bp += p.bp
                    local id = p.type
                    if
                        p.bp > 0
                        and (id == 2 or id == 4 or (id >= 6 and id <= 38 and id ~= 13 and id ~= 14))
                    then
                        armed = true
                    end
                end
            end
            table.insert(cells, {
                x = cx,
                y = cy,
                side = side,
                id = id,
                state = raft.state,
                bp = bp,
                type = raft.type,
                fighter = armed
                    and raft.state == 0
                    and raft.bp > 0
                    and raft.type ~= 1
                    and raft.type ~= 41,
            })
            local u, v = (cx - cy) / 2, (cx + cy) / 4
            minU = math.min(minU, u)
            maxU = math.max(maxU, u)
            minV = math.min(minV, v)
            maxV = math.max(maxV, v)
        end
    end
    self.art:ClearAllChildren()
    self.cells = cells
    if #cells == 0 then
        return false
    end
    local collision, wreckage, contact = false, false, false
    for _, a in cells do
        if a.side ~= 1 then
            continue
        end
        for _, b in cells do
            if b.side ~= 2 then
                continue
            end
            local d = math.abs(a.x - b.x) + math.abs(a.y - b.y)
            if d == 0 then
                collision = true
                a.collision = true
                b.collision = true
            end
            if d == 1 and a.state ~= 2 then
                if b.state == 2 then
                    wreckage = true
                else
                    contact = true
                    a.adjacent = true
                    b.adjacent = true
                end
            end
        end
    end
    local step =
        math.min(109, 590 / math.max(1, maxU - minU + 1), 225 / math.max(0.5, maxV - minV + 0.5))
    self.step = step
    local left = 320 - (maxU + minU) / 2 * step
    local top = 125 - (maxV + minV) / 2 * step
    table.sort(cells, function(a, b)
        if a.x + a.y == b.x + b.y then
            return a.x < b.x
        end
        return a.x + a.y < b.x + b.y
    end)
    for i, c in cells do
        local x0, y0 = left + (c.x - c.y) * step / 2, top + (c.x + c.y) * step / 4
        c.point = Vector2.new(x0, y0)
        local color = c.side == 1 and "green" or "red"
        local kind = c.state == 2 and "rp_battle_destroyed_" .. color
            or (
                (c.type == 1 or c.type == 41) and "rp_battle_core_" .. color .. "01"
                or "rp_battle_wood_" .. color .. "01"
            )
        sprite(self, kind, x0, y0, step, step * 62 / 109, 210 + math.min(i, 70))
        local label = Widgets.text(
            self.art,
            "BP" .. c.id,
            c.fighter and tostring(c.bp)
                or ((c.type == 1 or c.type == 41) and "Core" or "No fighters"),
            x0 - step / 2,
            y0 - 10,
            step,
            20,
            286
        )
        label.TextColor3 = c.fighter and Color3.new(1, 1, 1) or Color3.fromRGB(255, 175, 110)
        label.TextStrokeTransparency = 0.05
        label.TextSize = math.clamp(step * 0.17, 9, 16)
        if
            (c.side == 1 and selectedOwn == c.id or c.side == 2 and selectedEnemy == c.id)
            or c.collision
            or (self.onMove and c.adjacent)
        then
            sprite(self, "battle_ship_arrows", x0, y0, step * 0.52, step * 0.44, 287)
        end
    end
    self.valid = not collision and contact
    return self.valid
end

function BattlePlacementView:destroy()
    for _, c in self.connections do
        c:Disconnect()
    end
    self.root:Destroy()
end
return BattlePlacementView
