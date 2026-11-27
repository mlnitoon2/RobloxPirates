-- Offline inspection panels: original menu data when available, preview data otherwise.
local Hydra=require(game:GetService("ReplicatedStorage").Hydra)
local W=require(script.Parent.Widgets)
local PanelView={}
local definitions={
    Shop="menus/tabbed_menu_blueprints.xml",
    Inventory="menus/tabbed_menu_inventory.xml",
    Map="menus/piratemap_menu.xml",
}
function PanelView.open(parent,resources,kind,raft,gearCount,onClose)
    local frame=W.frame(parent,kind,0,0,640,400,Color3.fromRGB(16,43,62),200)
    local context
    local selected
    local function close()
        if context then context:destroy() end
        frame:Destroy();onClose()
    end
    local menu=resources:menu(definitions[kind])
    if menu then
        local pane=W.frame(frame,"OriginalMenu",0,0,640,400,nil,201)
        context=Hydra.MenuRedux.mount(pane,resources,menu,{},640,400)
        -- Original menu scripts depend on server-side data; provide a separate inspection overlay.
        pane.Visible=false
        selected=W.button(frame,"Original","Original XML preview",12,350,180,38,function() pane.Visible=not pane.Visible end)
    end
    W.text(frame,"Heading",string.upper(kind).."  •  OFFLINE PREVIEW",0,10,640,34,240).TextSize=20
    if kind=="Inventory" then
        W.text(frame,"Gears","Gears collected: "..gearCount,0,65,640,28,240)
        local y=110
        for _,c in pairs(raft.components) do
            W.text(frame,"Component",c.definition.name.."  |  BP "..c.bp,80,y,480,24,240)
            y+=26
        end
    elseif kind=="Map" then
        local cell=resources:raw("gfx/map/rp_map.png")
        local map=Hydra.Sprite.new(frame,resources)
        if map:setCell(cell) then map:pose(64,62,1,1,0,1,220)
        else W.text(frame,"Missing","Map artwork requires an uploaded asset ID.",0,115,640,40,240) end
        W.text(frame,"Info","Navigation data and travel requests are not connected.",0,315,640,24,240)
    else
        W.text(frame,"Info","Original shop layout inspection only",0,85,640,30,240)
        W.text(frame,"Missing","Catalogue, prices and purchases require recovered game data.",0,125,640,28,240)
    end
    W.button(frame,"Close","Back",516,350,112,38,close)
    return {close=close}
end
return PanelView
