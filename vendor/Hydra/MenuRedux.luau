-- Static Menu Redux layout adapter. Events are data, not executable source.
local Sprite = require(script.Parent.Sprite)
local Variable = require(script.Parent.Variable)
local Expression = require(script.Parent.Expression)
local MenuScript = require(script.Parent.MenuScript)
local BitmapFont = require(script.Parent.BitmapFont)
local NineSlice = require(script.Parent.NineSlice)
local Localization = require(script.Parent.Localization)
local MessageBus = require(script.Parent.MessageBus)
local MenuRedux = {}
local function child(n, tag)
    for _, c in ipairs(n.children or {}) do
        if c.tag == tag then
            return c
        end
    end
end
local function attr(n)
    return n and n.attrs or {}
end
local function anchor(h, v)
    return Vector2.new(
        h == "RIGHT" and 1 or h == "HCENTER" and 0.5 or 0,
        v == "BOTTOM" and 1 or v == "VCENTER" and 0.5 or 0
    )
end
local function val(v, w, h, default)
    if v == nil then
        return default
    end
    local value = Expression.evaluate(v, {
        screenWidth = function()
            return w
        end,
        screenHeight = function()
            return h
        end,
        deviceScaleX = function()
            return 1
        end,
        deviceScaleY = function()
            return 1
        end,
    })
    return tonumber(value) or default
end
local function properties(node, vars, width, height)
    local p = table.clone(node.props or {})
    for k, v in pairs(p) do
        if type(v) == "string" then
            p[k] = string.gsub(v, "%$[%w_]+", function(key)
                return vars[key] or key
            end)
        end
    end
    for _, event in ipairs(node.children or {}) do
        if event.tag == "event" and event.attrs.name == "onInit" then
            for key, expr in
                string.gmatch(event.text or "", 'component%("([^"]+)"%)%s*:%s*Set%w*%(([^\n;]+)%)')
            do
                if p[key] == nil then
                    p[key] = val(expr, width, height, nil)
                end
            end
        end
    end
    return p
end
function MenuRedux.mount(root, resources, definition, actions, width, height)
    actions = actions or {}
    local context = {
        elements = {},
        components = {},
        animations = {},
        unresolved = {},
        elementObjects = {},
        subscriptions = {},
    }
    local pending = {}
    context.bus = actions.bus or MessageBus.new()
    local localization = Localization.new((resources.data.localization or {}).en)
    local layout = {}
    local dimensions = {}
    local function element(n, parent, vars, prefix)
        local a = attr(n)
        vars = table.clone(vars)
        local children = table.clone(n.children or {})
        if n.tag == "template" then
            local template = (resources.data.templates or {})[a.type]
            if template then
                for _, c in ipairs(template.children or {}) do
                    if c.tag == "defaultTemplateVar" and vars[c.attrs.name] == nil then
                        vars[c.attrs.name] = c.attrs.equals
                    end
                end
                local replaced = {}
                for _, c in ipairs(children) do
                    if c.attrs and c.attrs.name then
                        replaced[c.tag .. ":" .. c.attrs.name] = true
                    end
                end
                for _, c in ipairs(template.children or {}) do
                    if
                        c.tag ~= "defaultTemplateVar"
                        and not replaced[c.tag .. ":" .. (c.attrs.name or "")]
                    then
                        table.insert(children, c)
                    end
                end
            else
                table.insert(context.unresolved, "template " .. tostring(a.type))
            end
        end
        for _, c in ipairs(children) do
            if c.tag == "templateVar" then
                vars[c.attrs.name] = c.attrs.equals
            end
        end
        local name = a.name or n.tag
        local key = prefix .. name
        local frame = Instance.new("Frame")
        frame.Name = name
        frame.BackgroundTransparency = 1
        frame.Parent = parent
        context.elements[key] = frame
        local elementObject = { vars = {} }
        context.elementObjects[key] = elementObject
        local merged = { children = children }
        local position, orientation, size =
            table.clone(attr(child(merged, "position"))),
            table.clone(attr(child(merged, "orientation"))),
            table.clone(attr(child(merged, "size")))
        -- A component may carry its own layout when the element has none.
        if next(position) == nil then
            for _, c in ipairs(children) do
                local pos = child(c, "position")
                if pos then
                    position = table.clone(attr(pos))
                    orientation = table.clone(attr(child(c, "orientation")))
                    break
                end
            end
        end
        local w, h = val(size.width, width, height, nil), val(size.height, width, height, nil)
        local visuals = {}
        local components = {}
        context.components[key] = components
        local function schedule(node, owner, component)
            for _, e in ipairs(node.children or {}) do
                if e.tag == "event" or e.tag == "function" then
                    table.insert(
                        pending,
                        { element = owner, component = component, event = e, key = key }
                    )
                end
            end
        end
        function elementObject:GetComponent(name)
            return components[name]
        end
        function elementObject:GetElement(name)
            return context.elementObjects[key .. "/" .. name]
        end
        function elementObject:parent()
            return context.elementObjects[prefix:sub(1, -2)]
        end
        function elementObject:name()
            return name
        end
        function elementObject:GetVar(n)
            if not self.vars[n] then
                self.vars[n] = Variable.new(
                    orientation[n] or (n == "visible" and 1 or 0),
                    function(value)
                        if n == "visible" then
                            frame.Visible = value ~= 0 and value ~= false
                        end
                        if n == "xOffset" or n == "yOffset" then
                            local l = layout[frame]
                            if l then
                                l.orientation[n] = value
                                context.dirty = true
                            end
                        end
                    end
                )
            end
            return self.vars[n]
        end
        function elementObject:DoStoredScript(n)
            context:dispatch(key, n)
        end
        function elementObject:SetupGenericListener(bus, message, event)
            if bus and bus.listen then
                local sub = bus:listen(message, function(msg)
                    context:dispatch(key, event, nil, msg)
                end)
                table.insert(context.subscriptions, sub)
            end
        end
        setmetatable(elementObject, {
            __call = function(self, n)
                return self:GetVar(n)
            end,
            __index = function(self, n)
                return components[n] or self:GetElement(n)
            end,
        })
        schedule(merged, elementObject, nil)
        local function register(c, p, apply)
            local object = { vars = {} }
            p.width = p.width or w or 0
            p.height = p.height or h or 0
            p.visible = p.visible == nil and 1 or p.visible
            function object:GetVar(name)
                if not self.vars[name] then
                    self.vars[name] = Variable.new(p[name], function(v)
                        p[name] = v
                        apply(name, v)
                    end)
                end
                return self.vars[name]
            end
            setmetatable(object, {
                __call = function(self, name)
                    return self:GetVar(name)
                end,
            })
            components[c.attrs.name or c.tag] = object
            schedule(c, elementObject, object)
            return object
        end
        for _, c in ipairs(children) do
            local p = properties(c, vars, width, height)
            local cell
            if
                c.tag == "spriteSheetComponent"
                or c.tag == "ninesliceComponent"
                or c.tag == "spriteComponent"
            then
                if p.sheetName and p.spriteName then
                    cell = resources:cell(p.sheetName, p.spriteName)
                elseif p.spriteName then
                    local path = p.spriteName
                    if not string.match(path, "%.[%w]+$") then
                        path = path .. ".png"
                    end
                    cell = resources:raw(path)
                end
                if cell and cell.w > 0 and cell.h > 0 then
                    w = w or tonumber(p.width) or cell.ow or cell.w
                    h = h or tonumber(p.height) or cell.oh or cell.h
                    local s = Sprite.new(frame, resources)
                    s:setCell(cell)
                    s:pose(
                        0,
                        0,
                        w / (cell.ow or cell.w),
                        h / (cell.oh or cell.h),
                        0,
                        p.visible == 0 and 0 or 1,
                        100 - math.clamp(tonumber(orientation.priority) or 0, -50, 50)
                    )
                    if c.tag == "ninesliceComponent" then
                        local slice = NineSlice.new(
                            frame,
                            resources,
                            cell,
                            {
                                left = tonumber(p.leftWidth) or 0,
                                right = tonumber(p.rightWidth) or 0,
                                top = tonumber(p.topHeight) or 0,
                                bottom = tonumber(p.bottomHeight) or 0,
                            },
                            w,
                            h,
                            s.gui.ZIndex
                        )
                        if slice then
                            s.gui.Visible = false
                            s.gui:Destroy()
                            s.gui = slice
                        end
                    end
                    table.insert(visuals, s.gui)
                    register(c, p, function(name, value)
                        if name == "visible" then
                            s.gui.Visible = value ~= 0 and s.gui.Image ~= ""
                        elseif name == "red" or name == "green" or name == "blue" then
                            s.gui.ImageColor3 = Color3.new(
                                tonumber(p.red) or 1,
                                tonumber(p.green) or 1,
                                tonumber(p.blue) or 1
                            )
                        elseif name == "spriteName" and p.sheetName then
                            local nextCell = resources:cell(p.sheetName, value)
                            if s:setCell(nextCell) then
                                s:pose(
                                    0,
                                    0,
                                    w / (nextCell.ow or nextCell.w),
                                    h / (nextCell.oh or nextCell.h),
                                    0,
                                    p.visible == 0 and 0 or 1,
                                    s.gui.ZIndex
                                )
                            end
                        end
                    end)
                end
            elseif c.tag == "textComponent" then
                local label = Instance.new("TextLabel")
                label.Name = c.attrs.name or "Text"
                label.BackgroundTransparency = 1
                label.Text = localization:getText(tostring(p.text or ""))
                label.TextColor3 =
                    Color3.new(tonumber(p.red) or 1, tonumber(p.green) or 1, tonumber(p.blue) or 1)
                label.TextSize = math.max(10, math.floor(20 * (tonumber(p.size) or 1)))
                label.Size = UDim2.fromScale(1, 1)
                label.ZIndex = 160
                label.Parent = frame
                local bitmap
                local function redraw()
                    local font = (resources.data.fonts or {})[p.font or ""]
                    label.Text = localization:getText(tostring(p.text or ""))
                    if font and resources:image(font.image) ~= "" then
                        if not bitmap then
                            bitmap = BitmapFont.new(frame, resources, font)
                        end
                        bitmap:draw(
                            label.Text,
                            w or 180,
                            h or 30,
                            tonumber(p.size) or 1,
                            p.multiline == 1,
                            p.autoScale == 1,
                            "CENTER",
                            label.TextColor3,
                            label.ZIndex
                        )
                        bitmap.root.Visible = p.visible ~= 0
                        label.Visible = false
                    else
                        label.Visible = p.visible ~= 0
                    end
                end
                register(c, p, function(name, value)
                    if name == "text" or name == "size" or name == "font" then
                        redraw()
                    elseif name == "visible" then
                        redraw()
                    elseif name == "red" or name == "green" or name == "blue" then
                        label.TextColor3 = Color3.new(
                            tonumber(p.red) or 1,
                            tonumber(p.green) or 1,
                            tonumber(p.blue) or 1
                        )
                    end
                end)
                w = w or 180
                h = h or 30
                redraw()
            elseif c.tag == "aeComponent" then
                local group = (resources.data.animations or {})[p.animationName or ""]
                local comp = group and group[p.animation or ""]
                if comp then
                    local anim = require(script.Parent.AEAnim).new(frame, resources, comp, group)
                    anim:play()
                    local component = register(c, p, function(name, value)
                        if name == "animation" and anim:hasAnimation(value) then
                            anim:setAnimation(value)
                            anim:play()
                        elseif name == "visible" then
                            anim:SetVisible(value ~= 0 and value ~= false)
                        end
                    end)
                    anim.finished = function()
                        context:dispatch(key, "onAnimationFinished", component)
                    end
                    table.insert(context.animations, anim)
                    w = w or comp.width
                    h = h or comp.height
                end
            end
        end
        frame.Size = UDim2.fromOffset(w or width, h or height)
        frame.AnchorPoint = anchor(orientation.hAnchor, orientation.vAnchor)
        local pa = anchor(position.hAnchor, position.vAnchor)
        if position.relativeTo == "SCREEN" then
            frame.Parent = root
        end
        frame.Position = UDim2.new(
            pa.X,
            val(orientation.xOffset, width, height, 0),
            pa.Y,
            val(orientation.yOffset, width, height, 0)
        )
        dimensions[frame] = Vector2.new(w or width, h or height)
        layout[frame] = {
            parent = parent,
            prefix = prefix,
            position = position,
            orientation = orientation,
            key = key,
        }
        if
            position.relativeTo
            and position.relativeTo ~= "SCREEN"
            and position.relativeTo ~= "element:name()"
            and not string.match(position.relativeTo, '^element:parent%(%)%["[^"]+"%]')
        then
            table.insert(context.unresolved, position.relativeTo)
        end
        for _, c in ipairs(children) do
            if c.tag == "element" or c.tag == "template" then
                element(c, frame, vars, key .. "/")
            elseif c.tag == "touchComponent" then
                local button = Instance.new("TextButton")
                button.Name = c.attrs.name or "Touch"
                button.Text = ""
                button.BackgroundTransparency = 1
                button.Size = UDim2.fromScale(1, 1)
                button.ZIndex = 190
                button.Parent = frame
                local action = actions[key] or actions[name]
                local hasEvent = false
                for _, e in ipairs(c.children or {}) do
                    if e.tag == "event" and e.attrs.name == "onTouchUp" then
                        hasEvent = true
                    end
                end
                local p = properties(c, vars, width, height)
                local component = register(c, p, function(var, value)
                    if var == "enabled" then
                        button.Active = value ~= 0
                        button.Visible = value ~= 0
                    end
                end)
                if action or hasEvent then
                    button.Activated:Connect(function()
                        if action then
                            action(context, key, component)
                        else
                            context:dispatch(key, "onTouchUp", component)
                        end
                    end)
                    button.InputBegan:Connect(function(input)
                        if
                            input.UserInputType == Enum.UserInputType.MouseButton1
                            or input.UserInputType == Enum.UserInputType.Touch
                        then
                            context:dispatch(key, "onTouchDown", component)
                            if components.UpSprite then
                                components.UpSprite("visible"):SetInt(0)
                            end
                            if components.DownSprite then
                                components.DownSprite("visible"):SetInt(1)
                            end
                        end
                    end)
                    button.InputEnded:Connect(function(input)
                        if
                            input.UserInputType == Enum.UserInputType.MouseButton1
                            or input.UserInputType == Enum.UserInputType.Touch
                        then
                            context:dispatch(key, "onTouchRelease", component)
                            if components.UpSprite then
                                components.UpSprite("visible"):SetInt(1)
                            end
                            if components.DownSprite then
                                components.DownSprite("visible"):SetInt(0)
                            end
                        end
                    end)
                else
                    button.Active = false
                    button.Visible = false
                end
            end
        end
        return frame
    end
    local container = Instance.new("Frame")
    container.Name = "MenuRedux"
    container.BackgroundTransparency = 1
    container.Size = UDim2.fromScale(1, 1)
    container.Parent = root
    -- Resolve SCREEN positions against the menu container so teardown is complete.
    root = container
    for _, n in ipairs(definition.children or {}) do
        if n.tag == "element" or n.tag == "template" then
            element(n, container, {}, "")
        end
    end
    local solved = {}
    local function solve(frame)
        if solved[frame] then
            return
        end
        solved[frame] = true
        local l = layout[frame]
        if not l then
            return
        end
        local reference = l.position.relativeTo
        local sibling = reference
            and (
                string.match(reference, '^element:parent%(%)%["([^"]+)"%]')
                or (
                    reference ~= "SCREEN"
                    and reference ~= "element:name()"
                    and reference:match("^[%w_%-]+$")
                )
            )
        if sibling then
            local target = context.elements[l.prefix .. sibling]
            if target and target ~= frame then
                solve(target)
                local size = dimensions[target]
                local a = anchor(l.position.hAnchor, l.position.vAnchor)
                local targetParent = target.Parent
                frame.Parent = targetParent
                local pos = target.Position
                local origin = target.AnchorPoint
                frame.Position = UDim2.new(
                    pos.X.Scale,
                    pos.X.Offset
                        + (a.X - origin.X) * size.X
                        + val(l.orientation.xOffset, width, height, 0),
                    pos.Y.Scale,
                    pos.Y.Offset
                        + (a.Y - origin.Y) * size.Y
                        + val(l.orientation.yOffset, width, height, 0)
                )
            else
                table.insert(context.unresolved, reference)
            end
        end
    end
    function context:solve()
        table.clear(solved)
        for frame, l in pairs(layout) do
            local pa = anchor(l.position.hAnchor, l.position.vAnchor)
            frame.Position = UDim2.new(
                pa.X,
                val(l.orientation.xOffset, width, height, 0),
                pa.Y,
                val(l.orientation.yOffset, width, height, 0)
            )
        end
        for frame in pairs(layout) do
            solve(frame)
        end
        self.dirty = false
    end
    context:solve()
    function context:GetComponent(elementPath, componentName)
        local group = self.components[elementPath]
        return group and group[componentName]
    end
    local function run(entry, ...)
        local e = entry.event
        local native = actions[entry.key .. ":" .. e.attrs.name]
        if native then
            native(context, entry.key, ...)
            return
        end
        local env = {
            element = entry.element,
            component = entry.component,
            msg = (...),
            screenWidth = function()
                return width
            end,
            screenHeight = function()
                return height
            end,
            deviceScaleX = function()
                return 1
            end,
            deviceScaleY = function()
                return 1
            end,
            print = function() end,
            math = { floor = math.floor, ceil = math.ceil, min = math.min, max = math.max, abs = math.abs },
            tonumber = tonumber,
            tostring = tostring,
            localize = function(k)
                return localization:getText(k)
            end,
        }
        for k, v in pairs(actions.environment or {}) do
            env[k] = v
        end
        local unsupported = MenuScript.run(e.text, env)
        if #unsupported > 0 then
            context.unsupported = context.unsupported or {}
            context.unsupported[entry.key .. ":" .. e.attrs.name] = unsupported
        end
    end
    local depth = 0
    function context:dispatch(elementPath, event, component, ...)
        if depth >= 16 then
            return
        end
        depth += 1
        for _, entry in ipairs(pending) do
            if
                entry.key == elementPath
                and entry.event.attrs.name == event
                and (component == nil or component == entry.component)
            then
                run(entry, ...)
            end
        end
        depth -= 1
        if self.dirty then
            self:solve()
        end
    end
    for _, event in ipairs({ "onInit", "onPostInit", "onPostSolve" }) do
        for _, entry in ipairs(pending) do
            if entry.event.attrs.name == event then
                run(entry)
            end
        end
        if context.dirty then
            context:solve()
        end
    end
    function context:destroy()
        for _, sub in ipairs(self.subscriptions) do
            sub:Disconnect()
        end
        for _, anim in ipairs(self.animations) do
            anim:destroy()
        end
        container:Destroy()
    end
    return context
end
return MenuRedux
