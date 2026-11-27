local RunService=game:GetService("RunService")
local UserInputService=game:GetService("UserInputService")
local Hydra=require(game:GetService("ReplicatedStorage").Hydra)
local DivingGame=require(script.Parent.DivingGame)
local W=require(script.Parent.Widgets)
local DiveView={}
local sheet="xml_resources/rp_diving.xml"
function DiveView.open(root,canvas,resources,onClose)
    local sim=DivingGame.new()
    local layer=W.frame(root,"Dive",0,0,640,400,Color3.fromRGB(7,32,52),200)
    local panel=W.frame(layer,"Water",219,29,202,281,Color3.fromRGB(20,87,117),201)
    panel.ClipsDescendants=true
    local sprites={}
    local function art(name,parent)
        local s=Hydra.Sprite.new(parent,resources)
        s:setCell(resources:cell(sheet,name))
        table.insert(sprites,s)
        return s
    end
    local function centered(s,x,y,z)
        if not s.cell then return end
        s:pose(x-(s.cell.ow or s.cell.w)/2,y-(s.cell.oh or s.cell.h)/2,1,1,0,1,z)
    end
    local bg=art("diving_bg",layer)
    bg:pose(210,22,1,1,0,1,201)
    local robot=art("rp_diving_robot_001",panel)
    local robotFallback=W.text(panel,"Robot","DIVER",70,95,64,40,215)
    local rope=W.frame(panel,"Rope",100,0,2,115,Color3.fromRGB(194,175,136),205)
    local gear=W.text(layer,"GearCount","Gears: 0",245,31,150,24,240)
    local time=W.text(layer,"Time","00:00:20",245,280,150,24,240)
    local title=W.text(layer,"Title","DIVING",210,0,220,22,240)
    local visuals={}
    local connections={}
    local closed=false
    local function close()
        if closed then return end
        closed=true
        for _,c in ipairs(connections) do c:Disconnect() end
        layer:Destroy()
        onClose(sim.gears)
    end
    local left=W.button(layer,"Left","◀",219,338,58,42,function() sim.targetX=math.clamp(sim.targetX-45,238,402) end)
    local right=W.button(layer,"Right","▶",363,338,58,42,function() sim.targetX=math.clamp(sim.targetX+45,238,402) end)
    local leave=W.button(layer,"Exit","Surface",281,338,78,42,function()
        if sim.finished then close() else sim:SaveYourself() end
    end)
    for _,v in ipairs({{left,-1},{right,1}}) do
        table.insert(connections,v[1].InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then sim.direction=v[2] end
        end))
    end
    local function inputEnd(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch or i.KeyCode==Enum.KeyCode.Left or i.KeyCode==Enum.KeyCode.Right or i.KeyCode==Enum.KeyCode.A or i.KeyCode==Enum.KeyCode.D then sim.direction=0 end
    end
    table.insert(connections,UserInputService.InputEnded:Connect(inputEnd))
    table.insert(connections,UserInputService.InputBegan:Connect(function(i,processed)
        if processed then return end
        if i.KeyCode==Enum.KeyCode.Left or i.KeyCode==Enum.KeyCode.A then sim.direction=-1
        elseif i.KeyCode==Enum.KeyCode.Right or i.KeyCode==Enum.KeyCode.D then sim.direction=1
        elseif i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
            local p=canvas:point(i.Position)
            if p.X>=219 and p.X<=421 and p.Y>=29 and p.Y<=310 then sim.targetX=math.clamp(p.X,238,402) end
        end
    end))
    table.insert(connections,RunService.RenderStepped:Connect(function(dt)
        sim:tick(dt)
        centered(robot,sim.x-219,sim.y-29,215)
        robotFallback.Visible=not robot.gui.Visible
        robotFallback.Position=UDim2.fromOffset(sim.x-219-32,sim.y-29-20)
        rope.Position=UDim2.fromOffset(sim.x-219+3,0)
        for item,v in pairs(visuals) do
            if not table.find(sim.items,item) then v.sprite:destroy();v.fallback:Destroy();visuals[item]=nil end
        end
        for _,item in ipairs(sim.items) do
            local v=visuals[item]
            if not v then
                local s=art(item.kind=="Mine" and "diving_mine" or "diving_gear",panel)
                local fallback=W.text(panel,item.kind,item.kind=="Mine" and "MINE" or "⚙",0,0,42,32,214)
                v={sprite=s,fallback=fallback};visuals[item]=v
            end
            centered(v.sprite,item.x-219,item.y-29,214)
            v.fallback.Visible=not v.sprite.gui.Visible
            v.fallback.Position=UDim2.fromOffset(item.x-219-21,item.y-29-16)
        end
        gear.Text="Gears: "..sim.gears
        time.Text=string.format("00:00:%02d",math.floor(sim.remaining))
        if sim.finished then title.Text="DIVE COMPLETE";leave.Text="Return";left.Active=false;right.Active=false end
    end))
    return {close=close}
end
return DiveView
