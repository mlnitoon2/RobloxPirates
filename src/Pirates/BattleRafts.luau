local Raft = require(script.Parent.Raft)
local RaftRenderer = require(script.Parent.RaftRenderer)
local OceanView = require(script.Parent.OceanView)
local Widgets = require(script.Parent.Widgets)

local BattleRafts = {}
BattleRafts.__index = BattleRafts

function BattleRafts.new(parent, resources, catalogue, centerX)
    local root = Widgets.frame(parent, "RaftScene", centerX - 145, 68, 290, 164, nil, 201)
    root.ClipsDescendants = true
    local ocean = OceanView.new(19)
    ocean.position = Vector2.new(145, 104)
    ocean.offset = Vector2.new(2.5, 2.5)
    ocean.zoom = 0.82

    return setmetatable({
        root = root,
        resources = resources,
        catalogue = catalogue,
        ocean = ocean,
        renderer = RaftRenderer.new(root, resources, 200),
    }, BattleRafts)
end

function BattleRafts:show(player, id)
    local row = player and player.rafts[id]
    self.root.Visible = row ~= nil
    if not row then
        return
    end

    local raft = Raft.new(row.id, Vector2.zero, row.bp)
    raft.definition = self.catalogue.objects[row.type]
    raft.state = row.state

    for _, part in row.components do
        local definition = self.catalogue.objects[part.type]
        if not definition then
            continue
        end
        if part.flipped == 1 then
            definition = table.clone(definition)
            definition.cells = {}
            for _, cell in self.catalogue.objects[part.type].cells do
                table.insert(definition.cells, Vector2.new(cell.Y, cell.X))
            end
        end
        local position = Vector2.new(part.x or 0, part.y or 0)
        raft.components[part.id] = {
            id = part.id,
            definition = definition,
            position = position,
            bp = part.bp,
            state = part.state,
            finish_at = part.finish_at,
        }
    end

    -- IDs may repeat across players; each side owns a separate renderer.
    if self.lastId ~= id then
        self.renderer:destroy()
        self.lastId = id
    end
    self.renderer:draw(raft, self.ocean)
end

function BattleRafts:fire(componentId)
    self.renderer:playAttack(componentId)
end

function BattleRafts:destroy()
    self.renderer:destroy()
    self.root:Destroy()
end

return BattleRafts
