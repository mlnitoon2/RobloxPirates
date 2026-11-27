local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local UIS=game:GetService("UserInputService")
local Hydra=require(RS:WaitForChild("Hydra"))
local Pirates=RS:WaitForChild("Pirates")
local Raft=require(Pirates.Raft)
local OceanView=require(Pirates.OceanView)
local W=require(Pirates.Widgets)
local DiveView=require(Pirates.DiveView)
local RaftRenderer=require(Pirates.RaftRenderer)
local PanelView=require(Pirates.PanelView)
local StoreDB=require(Pirates.StoreDB)
local ClientSession=require(Pirates.ClientSession)
local Hud=require(Pirates.Hud)
local GameClient=require(Pirates.GameClient)
local gameClient=GameClient.new()
local BattleView=require(Pirates.BattleView)
local RunService=game:GetService("RunService")
local resources=Hydra.Resources.new(require(RS.Generated),require(RS.AssetIds))
local canvas=Hydra.Canvas.new(Players.LocalPlayer:WaitForChild("PlayerGui"),640,400)
local root=canvas.root
local scene
local titleMenu
local ocean=OceanView.new(23)
local raft=Raft.new(1,Vector2.zero,100)
-- Local preview catalogue, not recovered server values.
local catalogue={
    {name="Wood",type=1,cells={Vector2.zero},bp=5,color=Color3.fromRGB(150,100,61)},
    {name="Cannon",type=1,cells={Vector2.zero,Vector2.new(1,0)},bp=15,color=Color3.fromRGB(69,77,83)},
    {name="Dive unit",type=1,cells={Vector2.zero,Vector2.new(0,1)},bp=10,color=Color3.fromRGB(111,130,133)}
}
raft:AddObject(1,catalogue[3],Vector2.new(1,1))
local store=StoreDB.new()
store:load({store_currency_data={{storecur_id=1,currency_name="gears",starting_amount=0}},
    store_group_data={{storegroup_id=1,group_name="preview"}},
    store_item_data={
        {storeitem_id=1,currency_id=1,price=2,amount=1,item_name="wood",item_title="Wood",group_name="preview",object_id=1},
        {storeitem_id=2,currency_id=1,price=5,amount=1,item_name="cannon",item_title="Cannon",group_name="preview",object_id=2},
        {storeitem_id=3,currency_id=1,price=8,amount=1,item_name="dive",item_title="Dive unit",group_name="preview",object_id=3},
    }})
local session=ClientSession.new(catalogue,store)
local pickedId=nil
local showGrid=false
local hud
local selection=1
local mode="Build"
local dive=nil
local overlay=nil
local battleOverlay=nil
local renderer=nil
local board,debugBoard,info,modeButton
local drag
local function clear()
    if titleMenu then titleMenu:destroy();titleMenu=nil end
    if hud then hud.destroy();hud=nil end
    if renderer then renderer:destroy();renderer=nil end
    if scene then scene:Destroy() end
    scene=W.frame(root,"Scene",0,0,640,400,nil,1)
end
local function diamond(parent,center,w,h,color,z)
    local a=W.frame(parent,"Cell",center.X-w/2,center.Y-h/2,w,h,nil,z)
    -- Two intersecting rotated squares approximate the isometric debug footprint.
    local tile=W.frame(a,"Footprint",w/2-h*.707/2,h/2-h*.707/2,h*.707,h*.707,color,z)
    tile.AnchorPoint=Vector2.new(.5,.5)
    tile.Position=UDim2.fromScale(.5,.5)
    tile.Size=UDim2.fromOffset(h*.91,h*.91)
    tile.Rotation=45
    return a
end
local function draw()
    if not board then return end
    debugBoard:ClearAllChildren()
    renderer.showGrid=showGrid
    local artwork,covered=renderer:draw(raft,ocean)
    local size=ocean.unit*ocean.zoom
    for y=0,5 do
        for x=0,5 do
            local p=Vector2.new(x,y)
            local center=ocean:WorldToScreen(raft.position+p)
            local id=raft.grid:getObjectAt(p)
            local col=id~=0 and raft.components[id].definition.color or Color3.fromRGB(115,81,50)
            if showGrid or not artwork or (id~=0 and not covered[id]) then diamond(debugBoard,center,size*2,size,col,10+x+y) end
            local c=raft.components[id]
            if c and c.position==p and not covered[id] then
                local txt=W.text(debugBoard,"Part",c.definition.name,center.X-35,center.Y-24,70,22,35+x+y)
                txt.TextSize=11
            end
        end
    end
    info.Text=string.format("BP %d   |   Gears %d   |   %s",raft:GetBattlePoints(),session.balances[1],mode=="Build" and (catalogue[selection].name.." ×"..(session.inventory[selection] or 0)) or mode)
end
local function showOcean()
    clear()
    scene.BackgroundColor3=Color3.fromRGB(21,92,125);scene.BackgroundTransparency=0
    board=W.frame(scene,"Ocean",0,0,640,400,nil,2)
    debugBoard=W.frame(scene,"Grid",0,0,640,400,nil,3)
    renderer=RaftRenderer.new(board,resources)
    info=W.text(scene,"HUD","",12,10,616,28,240)
    W.button(scene,"Wood","Wood",75,346,65,42,function() selection=1;mode="Build";modeButton.Text="Build";draw() end)
    W.button(scene,"Cannon","Cannon",145,346,68,42,function() selection=2;mode="Build";modeButton.Text="Build";draw() end)
    W.button(scene,"Diver","Dive unit",218,346,74,42,function() selection=3;mode="Build";modeButton.Text="Build";draw() end)
    modeButton=W.button(scene,"Mode","Build",297,346,78,42,function()
        local modes={"Build","Move","Remove","Repair"}
        mode=modes[(table.find(modes,mode) or 1)%#modes+1];pickedId=nil;modeButton.Text=mode;draw()
    end)
    W.button(scene,"Dive","Dive",380,346,72,42,function()
        if dive then return end
        local hidden={}
        for _,child in ipairs(scene:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible then child.Visible=false;table.insert(hidden,child) end
        end
        dive=DiveView.open(scene,canvas,resources,function(gears)
            for _,child in ipairs(hidden) do child.Visible=true end
            session:awardDive(gears);dive=nil;draw()
        end)
    end)
    W.button(scene,"ZoomOut","−",457,346,47,42,function() ocean:ZoomAt(.85,ocean.position);draw() end)
    W.button(scene,"ZoomIn","+",509,346,47,42,function() ocean:ZoomAt(1.18,ocean.position);draw() end)
    local function openPanel(kind)
        if overlay or dive then return end
        local hidden={}
        for _,child in ipairs(scene:GetChildren()) do if child:IsA("GuiObject") and child.Visible then child.Visible=false;table.insert(hidden,child) end end
        overlay=PanelView.open(scene,resources,kind,raft,session,function()
            for _,child in ipairs(hidden) do child.Visible=true end
            overlay=nil;draw()
        end)
    end
    hud=Hud.mount(scene,resources,{MainMenu=function() openPanel("Shop") end,PirateMap=function() openPanel("Map") end,QuestMenu=function() openPanel("Quests") end,EventNotification=function() showGrid=not showGrid;draw() end})
    W.text(scene,"Hint","Tap a cell to build/remove • Drag to pan",12,311,616,24,240)
    draw()
end
local function showTitle()
    clear()
    local original=resources:menu("menus/title.xml")
    local titleCell=resources:raw("gfx/menu/title_raft_pirates.png")
    local titleArt=titleCell.w>0 and resources:image(titleCell.image)~=""
    if original and titleArt then
        titleMenu=Hydra.MenuRedux.mount(scene,resources,original,{},640,400)
    end
    local title=W.text(scene,"Title","ROBLOX PIRATES",0,95,640,68,245)
    title.TextSize=36
    title.Visible=not titleArt
    local subtitle=W.text(scene,"Subtitle","Client reconstruction preview",0,164,640,35,245)
    subtitle.Visible=not titleArt
    local loginStatus=W.text(scene,"LoginStatus","",0,296,640,32,245)
    local busy=false
    local startButton
    local function start()
        if busy then return end
        busy=true;loginStatus.Text="Signing in…"
        local ok,reason=gameClient:login()
        if ok then showOcean() else loginStatus.Text=reason or "Login failed";busy=false end
    end
    startButton=Hud.button(scene,resources,"SetSail","btn_set_sail","SET SAIL",230,240,180,48,start)
end
UIS.InputBegan:Connect(function(input,processed)
    if processed or dive or overlay or battleOverlay or not board or not board.Parent then return end
    if input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch and input.UserInputType~=Enum.UserInputType.MouseButton2 then return end
    local p=canvas:point(input.Position)
    if p.X<0 or p.X>640 or p.Y<42 or p.Y>310 then return end
    drag={input=input,last=p,start=p,moved=false,panOnly=input.UserInputType==Enum.UserInputType.MouseButton2}
end)
UIS.InputChanged:Connect(function(input)
    if dive or overlay or battleOverlay or not board or not board.Parent then return end
    if input.UserInputType==Enum.UserInputType.MouseWheel then
        local mouse=canvas:point(UIS:GetMouseLocation())
        if mouse.Y>=42 and mouse.Y<=310 then ocean:ZoomAt(input.Position.Z>0 and 1.12 or 1/1.12,mouse);draw() end
    elseif drag and (input==drag.input or (drag.input.UserInputType~=Enum.UserInputType.Touch and input.UserInputType==Enum.UserInputType.MouseMovement)) then
        local p=canvas:point(input.Position)
        if (p-drag.start).Magnitude>5 then drag.moved=true end
        if drag.moved then ocean:Pan(p-drag.last);draw() end
        drag.last=p
    end
end)
UIS.InputEnded:Connect(function(input)
    if not drag or input~=drag.input then return end
    local d=drag;drag=nil
    if dive or overlay or battleOverlay or d.moved or d.panOnly then return end
    local w=ocean:ScreenToWorld(d.start)-raft.position
    local p=Vector2.new(math.floor(w.X+.5),math.floor(w.Y+.5))
    local id=raft.grid:getObjectAt(p)
    local message
    if mode=="Remove" then session:remove(raft,id)
    elseif mode=="Repair" then local _,m=session:repair(raft,id);message=m
    elseif mode=="Move" then
        if pickedId then
            if raft:MoveObject(pickedId,p) then pickedId=nil else message="Invalid placement" end
        elseif id~=0 then pickedId=id;message="Select destination" end
    else local _,m=session:place(raft,selection,p);message=m end
    draw()
    if message then info.Text=message end
end)
RunService.Heartbeat:Connect(function()
    if gameClient.battle.phase=="Idle" or battleOverlay or dive or overlay or not board or not board.Parent then return end
    local hidden={}
    for _,child in ipairs(scene:GetChildren()) do if child:IsA("GuiObject") and child.Visible then child.Visible=false;table.insert(hidden,child) end end
    battleOverlay=BattleView.open(scene,resources,gameClient,function()
        for _,child in ipairs(hidden) do if child.Parent then child.Visible=true end end
        battleOverlay=nil;draw()
    end)
end)
showTitle()
