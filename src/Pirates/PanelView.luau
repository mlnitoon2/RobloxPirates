local Hydra=require(game:GetService("ReplicatedStorage").Hydra)
local W=require(script.Parent.Widgets)
local PanelView={}
local zones={
    {"The Big Blue","map_big_blue"},
    {"Davy Jones' Doorstep","map_davey_jones_doorstep"},
    {"Mermaid's Ball","map_mermaids_ball"},
    {"Nessie's Palace","map_nessies_palace"},
    {"Sailor's Sea","map_sailers_sea"},
}
function PanelView.open(parent,resources,kind,raft,session,onClose)
    local frame=W.frame(parent,kind,0,0,640,400,Color3.fromRGB(16,43,62),200)
    local context
    local body=W.frame(frame,"Content",0,45,640,285,nil,201)
    local status=W.text(frame,"Status","",12,325,616,20,245)
    local function clearBody()
        if context then context:destroy();context=nil end
        body:ClearAllChildren()
    end
    local function close() clearBody();frame:Destroy();onClose() end
    local heading=W.text(frame,"Heading","",0,8,640,34,240);heading.TextSize=20
    local current=kind
    local function list()
        local scrolling=Instance.new("ScrollingFrame")
        scrolling.Name="Items";scrolling.BackgroundTransparency=1;scrolling.BorderSizePixel=0
        scrolling.Size=UDim2.fromOffset(600,280);scrolling.Position=UDim2.fromOffset(20,0)
        scrolling.AutomaticCanvasSize=Enum.AutomaticSize.Y;scrolling.CanvasSize=UDim2.new();scrolling.ScrollBarThickness=5
        scrolling.Parent=body;scrolling.ZIndex=210
        return scrolling
    end
    local show
    show=function(tab)
        current=tab;clearBody();heading.Text=string.upper(tab).."  •  OFFLINE"
        status.Text="Gears: "..(session.balances[1] or 0)
        if tab=="Shop" then
            local scroll=list()
            local rows={}
            for _,row in pairs(session.store.items) do table.insert(rows,row) end
            table.sort(rows,function(a,b) return a.storeitem_id<b.storeitem_id end)
            for i,row in ipairs(rows) do
                local y=(i-1)*62
                local block=W.frame(scroll,"Item"..i,0,y,580,56,Color3.fromRGB(35,61,80),220)
                W.text(block,"Item",row.item_title.." ×"..row.amount,4,0,300,26,240)
                W.text(block,"Cost",row.price.." gears",4,26,300,24,240)
                W.button(block,"Buy","Buy",445,8,120,40,function()
                    local ok,message=session:purchase(row.storeitem_id)
                    if ok then show("Shop") end
                    status.Text=message.."  |  Gears: "..(session.balances[1] or 0)
                end)
            end
        elseif tab=="Inventory" then
            local scroll=list()
            for i,def in ipairs(session.catalogue) do
                local deployed=0
                for _,part in pairs(raft.components) do if part.definition==def then deployed+=1 end end
                W.text(scroll,"Item"..i,def.name.."  |  Owned: "..(session.inventory[i] or 0).."  |  Built: "..deployed,0,(i-1)*38,580,34,240)
            end
        elseif tab=="Map" then
            local selected=1
            for i,z in ipairs(zones) do if z[2]==session.zone then selected=i end end
            local mapFrame=W.frame(body,"Map",140,0,390,276,nil,215)
            local function renderMap()
                mapFrame:ClearAllChildren()
                local zone=zones[selected]
                local data=(resources.data.maps or {})[zone[2]]
                if data and resources:image(data.image)~="" then
                    local map=Hydra.TileMap.mount(mapFrame,resources,data,.7)
                    map.Position=UDim2.fromOffset(0,2)
                else
                    W.text(mapFrame,"Missing","Map data or image ID unavailable",0,90,390,40,240)
                end
                status.Text=zone[1]..(session.zone==zone[2] and " • Current zone" or " • Preview")
            end
            for i,z in ipairs(zones) do
                local button=W.button(body,"Zone"..i,z[1],8,(i-1)*48,128,42,function() selected=i;renderMap() end)
                button.TextSize=11
            end
            W.button(body,"Travel","Travel (local)",500,235,130,40,function() session.zone=zones[selected][2];renderMap() end)
            renderMap()
        elseif tab=="Quests" then
            W.text(body,"NoQuests","No quest data loaded.",0,70,640,30,240)
        end
    end
    for i,name in ipairs({"Shop","Inventory","Map","Quests"}) do
        W.button(frame,name,name,8+(i-1)*105,350,100,38,function() show(name) end)
    end
    W.button(frame,"Close","Back",516,350,112,38,close)
    show(current)
    return {close=close}
end
return PanelView
