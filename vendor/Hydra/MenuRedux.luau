-- Static Menu Redux layout adapter. Events are data, not executable source.
local Sprite=require(script.Parent.Sprite)
local Variable=require(script.Parent.Variable)
local MenuRedux={}
local function child(n,tag)
    for _,c in ipairs(n.children or {}) do if c.tag==tag then return c end end
end
local function attr(n) return n and n.attrs or {} end
local function anchor(h,v)
    return Vector2.new(h=="RIGHT" and 1 or h=="HCENTER" and .5 or 0,v=="BOTTOM" and 1 or v=="VCENTER" and .5 or 0)
end
local function val(v,w,h,default)
    if not v then return default end
    local number=tonumber(v)
    if number then return number end
    local text=string.gsub(v,"screenWidth%(%)",tostring(w))
    text=string.gsub(text,"screenHeight%(%)",tostring(h))
    local a,op,b=string.match(text,"^%s*(-?[%d%.]+)%s*([*/+-])%s*(-?[%d%.]+)%s*$")
    a,b=tonumber(a),tonumber(b)
    if a and b then
        if op=="+" then return a+b elseif op=="-" then return a-b elseif op=="*" then return a*b elseif b~=0 then return a/b end
    end
    return tonumber(text) or default
end
local function properties(node,vars)
    local p=table.clone(node.props or {})
    for k,v in pairs(p) do
        if type(v)=="string" then
            p[k]=string.gsub(v,"%$[%w_]+",function(key) return vars[key] or key end)
        end
    end
    return p
end
function MenuRedux.mount(root,resources,definition,actions,width,height)
    actions=actions or {}
    local context={elements={},components={},animations={},unresolved={}}
    local layout={}
    local dimensions={}
    local function element(n,parent,vars,prefix)
        local a=attr(n)
        vars=table.clone(vars)
        local children=table.clone(n.children or {})
        if n.tag=="template" then
            local template=(resources.data.templates or {})[a.type]
            if template then
                for _,c in ipairs(template.children or {}) do
                    if c.tag=="defaultTemplateVar" and vars[c.attrs.name]==nil then vars[c.attrs.name]=c.attrs.equals end
                end
                local replaced={}
                for _,c in ipairs(children) do if c.attrs and c.attrs.name then replaced[c.tag..":"..c.attrs.name]=true end end
                for _,c in ipairs(template.children or {}) do
                    if c.tag~="defaultTemplateVar" and not replaced[c.tag..":"..(c.attrs.name or "")] then table.insert(children,c) end
                end
            else table.insert(context.unresolved,"template "..tostring(a.type)) end
        end
        for _,c in ipairs(children) do if c.tag=="templateVar" then vars[c.attrs.name]=c.attrs.equals end end
        local name=a.name or n.tag
        local key=prefix..name
        local frame=Instance.new("Frame")
        frame.Name=name
        frame.BackgroundTransparency=1
        frame.Parent=parent
        context.elements[key]=frame
        local merged={children=children}
        local position,orientation,size=attr(child(merged,"position")),attr(child(merged,"orientation")),attr(child(merged,"size"))
        -- A component may carry its own layout when the element has none.
        if next(position)==nil then
            for _,c in ipairs(children) do
                local pos=child(c,"position")
                if pos then position=attr(pos);orientation=attr(child(c,"orientation"));break end
            end
        end
        local w,h=val(size.width,width,height,nil),val(size.height,width,height,nil)
        local visuals={}
        local components={}
        context.components[key]=components
        local function register(c,p,apply)
            local object={vars={}}
            function object:GetVar(name)
                if not self.vars[name] then self.vars[name]=Variable.new(p[name],function(v) p[name]=v;apply(name,v) end) end
                return self.vars[name]
            end
            setmetatable(object,{__call=function(self,name) return self:GetVar(name) end})
            components[c.attrs.name or c.tag]=object
            return object
        end
        for _,c in ipairs(children) do
            local p=properties(c,vars)
            local cell
            if c.tag=="spriteSheetComponent" or c.tag=="ninesliceComponent" or c.tag=="spriteComponent" then
                if p.sheetName and p.spriteName then cell=resources:cell(p.sheetName,p.spriteName)
                elseif p.spriteName then
                    local path=p.spriteName
                    if not string.match(path,"%.[%w]+$") then path=path..".png" end
                    cell=resources:raw(path)
                end
                if cell and cell.w>0 and cell.h>0 then
                    w=w or tonumber(p.width) or cell.ow or cell.w;h=h or tonumber(p.height) or cell.oh or cell.h
                    local s=Sprite.new(frame,resources)
                    s:setCell(cell)
                    s:pose(0,0,w/(cell.ow or cell.w),h/(cell.oh or cell.h),0,p.visible==0 and 0 or 1,100-math.clamp(tonumber(orientation.priority) or 0,-50,50))
                    table.insert(visuals,s.gui)
                    register(c,p,function(name,value)
                        if name=="visible" then s.gui.Visible=value~=0 and s.gui.Image~=""
                        elseif name=="red" or name=="green" or name=="blue" then s.gui.ImageColor3=Color3.new(tonumber(p.red) or 1,tonumber(p.green) or 1,tonumber(p.blue) or 1)
                        elseif name=="spriteName" and p.sheetName then
                            local nextCell=resources:cell(p.sheetName,value)
                            if s:setCell(nextCell) then s:pose(0,0,w/(nextCell.ow or nextCell.w),h/(nextCell.oh or nextCell.h),0,p.visible==0 and 0 or 1,s.gui.ZIndex) end
                        end
                    end)
                end
            elseif c.tag=="textComponent" then
                local label=Instance.new("TextLabel")
                label.Name=c.attrs.name or "Text"
                label.BackgroundTransparency=1
                label.Text=tostring(p.text or "")
                label.TextColor3=Color3.new(tonumber(p.red) or 1,tonumber(p.green) or 1,tonumber(p.blue) or 1)
                label.TextSize=math.max(10,math.floor(20*(tonumber(p.size) or 1)))
                label.Size=UDim2.fromScale(1,1)
                label.ZIndex=160
                label.Parent=frame
                register(c,p,function(name,value)
                    if name=="text" then label.Text=tostring(value)
                    elseif name=="visible" then label.Visible=value~=0
                    elseif name=="red" or name=="green" or name=="blue" then label.TextColor3=Color3.new(tonumber(p.red) or 1,tonumber(p.green) or 1,tonumber(p.blue) or 1) end
                end)
                w=w or 180;h=h or 30
            elseif c.tag=="aeComponent" then
                local group=(resources.data.animations or {})[p.animationName or ""]
                local comp=group and group[p.animation or ""]
                if comp then
                    local anim=require(script.Parent.AEAnim).new(frame,resources,comp,group)
                    anim:play()
                    register(c,p,function(name,value)
                        if name=="animation" and anim:hasAnimation(value) then anim:setAnimation(value);anim:play()
                        elseif name=="visible" then for _,s in ipairs(anim.sprites) do s.gui.Visible=value~=0 end end
                    end)
                    table.insert(context.animations,anim)
                    w=w or comp.width;h=h or comp.height
                end
            end
        end
        frame.Size=UDim2.fromOffset(w or width,h or height)
        frame.AnchorPoint=anchor(orientation.hAnchor,orientation.vAnchor)
        local pa=anchor(position.hAnchor,position.vAnchor)
        if position.relativeTo=="SCREEN" then frame.Parent=root end
        frame.Position=UDim2.new(pa.X,val(orientation.xOffset,width,height,0),pa.Y,val(orientation.yOffset,width,height,0))
        dimensions[frame]=Vector2.new(w or width,h or height)
        layout[frame]={parent=parent,prefix=prefix,position=position,orientation=orientation,key=key}
        if position.relativeTo and position.relativeTo~="SCREEN" and position.relativeTo~="element:name()" and not string.match(position.relativeTo,'^element:parent%(%)%["[^"]+"%]') then table.insert(context.unresolved,position.relativeTo) end
        for _,c in ipairs(children) do
            if c.tag=="element" or c.tag=="template" then element(c,frame,vars,key.."/")
            elseif c.tag=="touchComponent" then
                local button=Instance.new("TextButton")
                button.Name=c.attrs.name or "Touch"
                button.Text="";button.BackgroundTransparency=1;button.Size=UDim2.fromScale(1,1)
                button.ZIndex=190;button.Parent=frame
                local action=actions[key] or actions[name]
                local p=properties(c,vars)
                local component=register(c,p,function(var,value)
                    if var=="enabled" then button.Active=value~=0;button.Visible=value~=0 end
                end)
                if action then
                    button.Activated:Connect(function() action(context,key,component) end)
                    button.InputBegan:Connect(function(input)
                        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
                            if components.UpSprite then components.UpSprite("visible"):SetInt(0) end
                            if components.DownSprite then components.DownSprite("visible"):SetInt(1) end
                        end
                    end)
                    button.InputEnded:Connect(function(input)
                        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
                            if components.UpSprite then components.UpSprite("visible"):SetInt(1) end
                            if components.DownSprite then components.DownSprite("visible"):SetInt(0) end
                        end
                    end)
                else button.Active=false;button.Visible=false end
            end
        end
        return frame
    end
    local container=Instance.new("Frame")
    container.Name="MenuRedux";container.BackgroundTransparency=1;container.Size=UDim2.fromScale(1,1);container.Parent=root
    -- Resolve SCREEN positions against the menu container so teardown is complete.
    root=container
    for _,n in ipairs(definition.children or {}) do if n.tag=="element" or n.tag=="template" then element(n,container,{},"") end end
    local solved={}
    local function solve(frame)
        if solved[frame] then return end
        solved[frame]=true
        local l=layout[frame]
        if not l then return end
        local reference=l.position.relativeTo
        local sibling=reference and string.match(reference,'^element:parent%(%)%["([^"]+)"%]')
        if sibling then
            local target=context.elements[l.prefix..sibling]
            if target and target~=frame then
                solve(target)
                local size=dimensions[target]
                local a=anchor(l.position.hAnchor,l.position.vAnchor)
                local targetParent=target.Parent
                frame.Parent=targetParent
                local pos=target.Position
                local origin=target.AnchorPoint
                frame.Position=UDim2.new(pos.X.Scale,pos.X.Offset+(a.X-origin.X)*size.X+val(l.orientation.xOffset,width,height,0),pos.Y.Scale,pos.Y.Offset+(a.Y-origin.Y)*size.Y+val(l.orientation.yOffset,width,height,0))
            else table.insert(context.unresolved,reference) end
        end
    end
    for frame in pairs(layout) do solve(frame) end
    function context:GetComponent(elementPath,componentName)
        local group=self.components[elementPath]
        return group and group[componentName]
    end
    function context:dispatch(elementPath,event,...)
        local handler=actions[elementPath..":"..event]
        if handler then return handler(self,elementPath,...) end
    end
    function context:destroy()
        for _,anim in ipairs(self.animations) do anim:destroy() end
        container:Destroy()
    end
    return context
end
return MenuRedux
