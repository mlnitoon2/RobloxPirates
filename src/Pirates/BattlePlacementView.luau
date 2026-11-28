local Widgets = require(script.Parent.Widgets)
local BattlePlacementView = {}
BattlePlacementView.__index = BattlePlacementView

function BattlePlacementView.new(parent)
    local root =
        Widgets.frame(parent, "FleetPlacement", 130, 65, 380, 166, Color3.fromRGB(18, 69, 92), 350)
    root.ClipsDescendants = true
    return setmetatable({ root = root, key = "" }, BattlePlacementView)
end

function BattlePlacementView:show(own, enemy, x, y)
    local cells = {}
    local lowX, lowY, highX, highY = math.huge, math.huge, -math.huge, -math.huge
    for side, player in { own, enemy } do
        for id, raft in player.rafts do
            local cx, cy =
                (raft.x or 0) + (side == 1 and x or 0), (raft.y or 0) + (side == 1 and y or 0)
            table.insert(cells, { x = cx, y = cy, side = side, id = id, state = raft.state })
            lowX, lowY = math.min(lowX, cx), math.min(lowY, cy)
            highX, highY = math.max(highX, cx), math.max(highY, cy)
        end
    end
    self.root:ClearAllChildren()
    if #cells == 0 then
        return false
    end
    local collision, wreckage, contact = false, false, false
    for _, first in cells do
        if first.side ~= 1 then
            continue
        end
        for _, second in cells do
            if second.side ~= 2 then
                continue
            end
            local distance = math.abs(first.x - second.x) + math.abs(first.y - second.y)
            if distance == 0 then
                collision = true
            end
            if distance == 1 and first.state ~= 2 then
                if second.state == 2 then
                    wreckage = true
                else
                    contact = true
                    first.adjacent = true
                    second.adjacent = true
                end
            end
        end
    end
    local valid = not collision and (not wreckage or contact)
    local step = math.min(28, 340 / (highX - lowX + 1), 138 / (highY - lowY + 1))
    local left = (380 - (highX - lowX + 1) * step) / 2
    local top = (166 - (highY - lowY + 1) * step) / 2
    for _, cell in cells do
        local color = cell.state == 2 and Color3.fromRGB(96, 96, 96)
            or cell.side == 1 and Color3.fromRGB(67, 163, 101)
            or Color3.fromRGB(184, 76, 73)
        local tile = Widgets.frame(
            self.root,
            "Raft" .. cell.id,
            left + (cell.x - lowX) * step,
            top + (cell.y - lowY) * step,
            step - 1,
            step - 1,
            color,
            351
        )
        if cell.adjacent then
            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(255, 225, 135)
            stroke.Thickness = 2
            stroke.Parent = tile
        end
    end
    return valid
end

function BattlePlacementView:destroy()
    self.root:Destroy()
end
return BattlePlacementView
