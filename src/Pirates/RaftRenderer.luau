local Hydra=require(game:GetService("ReplicatedStorage").Hydra)
local RaftRenderer={}
RaftRenderer.__index=RaftRenderer
function RaftRenderer.new(parent,resources)
    return setmetatable({parent=parent,resources=resources,sprites={}},RaftRenderer)
end
function RaftRenderer:draw(raft,ocean)
    for _,s in ipairs(self.sprites) do s:destroy() end
    table.clear(self.sprites)
    local function drawCell(cell,center,scale,z)
        if not cell or cell.w<=0 or cell.h<=0 then return false end
        local s=Hydra.Sprite.new(self.parent,self.resources)
        table.insert(self.sprites,s)
        if not s:setCell(cell) then return false end
        s:pose(center.X-(cell.ow or cell.w)*scale/2,center.Y-(cell.oh or cell.h)*scale/2,scale,scale,0,1,z)
        return true
    end
    local center=ocean:WorldToScreen(raft.position+Vector2.new(2.5,2.5))
    local base=self.resources:raw("gfx/rafts/raft_wood.png")
    local scale=ocean.unit*12*ocean.zoom/(base.w>0 and base.w or 384)
    local visible=drawCell(base,center,scale,5)
    local covered={}
    for id,c in pairs(raft.components) do
        local p=ocean:WorldToScreen(raft.position+c.position)
        local cell
        if c.definition.name=="Cannon" then
            cell=self.resources:cell("xml_resources/texture_raft_cannons.xml","raft_cannon_01")
        elseif c.definition.name=="Dive unit" then
            cell=self.resources:cell("xml_resources/texture_core_dive_unit.xml","c_dive_01")
        elseif c.definition.name=="Wood" then
            cell=self.resources:cell("xml_resources/rp_footprint.xml","footprint_000")
        end
        local width=c.definition.name=="Dive unit" and ocean.unit*3 or ocean.unit*1.5
        if cell and drawCell(cell,p,width*ocean.zoom/(cell.ow or cell.w),40+c.position.X+c.position.Y) then covered[id]=true end
    end
    return visible,covered
end
function RaftRenderer:destroy()
    for _,s in ipairs(self.sprites) do s:destroy() end
    table.clear(self.sprites)
end
return RaftRenderer
