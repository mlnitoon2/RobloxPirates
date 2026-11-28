local Swipe = require(script.Parent.Swipe)
-- Static Menu Redux layout adapter. Events are data, not executable source.
local UserInputService = game:GetService("UserInputService")

local Sprite = require(script.Parent.Sprite)
local Variable = require(script.Parent.Variable)
local Expression = require(script.Parent.Expression)
local MenuScript = require(script.Parent.MenuScript)
local BitmapFont = require(script.Parent.BitmapFont)
local NineSlice = require(script.Parent.NineSlice)
local Localization = require(script.Parent.Localization)
local MessageBus = require(script.Parent.MessageBus)
local FrameScheduler = require(script.Parent.FrameScheduler)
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

local function substitute(source, variables)
    if type(source) ~= "string" then
        return source
    end

    local function replace(text, quoted)
        return (
            text:gsub("%$[%w_]+", function(key)
                local value = variables[key]
                if value == nil then
                    return key
                end
                value = tostring(value)
                if quoted then
                    value = value:match("^'(.*)'$") or value:match('^"(.*)"$') or value
                end
                return value
            end)
        )
    end

    -- Substitute template expressions outside quotes, and string values inside them.
    local parts = {}
    local at = 1
    while at <= #source do
        local begin = source:find("['\"]", at)
        if not begin then
            table.insert(parts, replace(source:sub(at), false))
            break
        end
        table.insert(parts, replace(source:sub(at, begin - 1), false))
        local quote = source:sub(begin, begin)
        local finish = begin + 1
        while finish <= #source do
            local character = source:sub(finish, finish)
            if character == "\\" then
                finish += 2
            elseif character == quote then
                break
            else
                finish += 1
            end
        end
        table.insert(
            parts,
            quote
                .. replace(source:sub(begin + 1, finish - 1), true)
                .. (finish <= #source and quote or "")
        )
        at = finish + 1
    end
    return table.concat(parts)
end

local function properties(node, variables, width, height)
    local properties = table.clone(node.props or {})
    local environment = {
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
    }

    for key, value in properties do
        if type(value) == "string" then
            local substituted = substitute(value, variables)
            properties[key] = substituted:match("^'(.*)'$")
                or substituted:match('^"(.*)"$')
                or substituted
        end
    end

    -- Capture only component property assignments in onInit before selecting art.
    -- The complete event is evaluated later when all siblings have been mounted.
    for _, event in node.children or {} do
        if event.tag == "event" and event.attrs.name == "onInit" then
            local source =
                substitute(event.text or "", variables):gsub("component:GetVar%(", "component(")
            for key, expression in source:gmatch('component%("([^"]+)"%)%s*:%s*Set%w*%(([^\n;]+)%)') do
                local value, err = Expression.evaluate(expression, environment)
                if not err and value ~= nil then
                    properties[key] = value
                end
            end
        end
    end

    return properties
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
    local scriptGlobals = {}
    context.bus = actions.bus or MessageBus.new()
    local localization = Localization.new((resources.data.localization or {}).en)
    local soundEngine = require(script.Parent.SoundEngine).new(resources)
    local layout = {}
    local dimensions = {}
    local tickEntries = {}
    local swipes = {}
    local spriteTicks = {}
    local touchComponents = {}
    local frameByObject = {}
    local templateSequence = 0
    local destroyed = false
    local pendingByKey = {}
    local tickConnection
    local ensureTicker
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
                    replaced[c.tag .. ":" .. ((c.attrs and c.attrs.name) or "")] = true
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
        frame.ZIndex = math.max(1, (actions.zOffset or 0) + 1)
        context.elements[key] = frame
        local elementObject = { vars = {} }
        local elementProps = properties(n, vars, width, height)
        local isBar = n.tag == "barElement" or n.tag == "sliderElement"
        local isSlider = n.tag == "sliderElement"
        frame.ClipsDescendants = tonumber(elementProps.clipChildren) == 1
            or elementProps.clipChildren == true
        frameByObject[elementObject] = frame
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
        local w, h =
            val(size.width or size.w, width, height, nil),
            val(size.height or size.h, width, height, nil)
        local visuals = {}
        local components = {}
        context.components[key] = components
        local updateBar
        local function schedule(node, owner, component)
            for _, e in ipairs(node.children or {}) do
                if e.tag == "event" or e.tag == "function" then
                    local entry = {
                        element = owner,
                        component = component,
                        event = e,
                        key = key,
                        variables = table.clone(vars),
                    }
                    table.insert(pending, entry)
                    local indexKey = key .. ":" .. e.attrs.name
                    local entries = pendingByKey[indexKey] or {}
                    pendingByKey[indexKey] = entries
                    table.insert(entries, entry)
                end
            end
        end
        function elementObject:root()
            return context
        end

        function elementObject:GetReceiver()
            return self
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
        function elementObject:getSize()
            return dimensions[frame] or Vector2.zero
        end
        function elementObject:absW()
            return self:getSize().X
        end
        function elementObject:absH()
            return self:getSize().Y
        end
        function elementObject:absX()
            return self:GetVar("absX"):GetFloat()
        end
        function elementObject:absY()
            return self:GetVar("absY"):GetFloat()
        end

        function elementObject:setSize(newSize)
            frame.Size = UDim2.fromOffset(newSize.X, newSize.Y)
            dimensions[frame] = newSize
            context.dirty = true
        end

        function elementObject:name()
            return name
        end
        function elementObject:GetVar(n)
            if n == "absW" or n == "absH" then
                return Variable.new(n == "absW" and self:absW() or self:absH())
            end
            if n == "absX" or n == "absY" then
                local scale = root.AbsoluteSize / Vector2.new(width, height)
                local pos = frame.AbsolutePosition - root.AbsolutePosition
                local value = n == "absX" and pos.X / math.max(scale.X, 0.0001)
                    or pos.Y / math.max(scale.Y, 0.0001)
                return Variable.new(value)
            end
            if not self.vars[n] then
                self.vars[n] = Variable.new(
                    if elementProps[n] ~= nil
                        then elementProps[n]
                        else orientation[n] or (n == "visible" and 1 or 0),
                    function(value)
                        elementProps[n] = value
                        if n == "visible" then
                            frame.Visible = value ~= 0 and value ~= false
                        elseif n == "clipChildren" then
                            frame.ClipsDescendants = value == true or tonumber(value) == 1
                        elseif isBar and (n == "percent" or n == "horizontal") and updateBar then
                            updateBar()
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
        function elementObject:DoStoredScript(n, ...)
            context:dispatch(key, n, nil, ...)
        end
        local listeners = {}
        function elementObject:SetupGenericListener(bus, message, event)
            if bus == self then
                bus = context.bus
            end
            if bus and bus.listen then
                local listenerKey = message .. ":" .. event
                if listeners[listenerKey] then
                    return
                end
                local sub = bus:listen(message, function(msg)
                    if type(msg) == "table" and msg.receiver and msg.receiver ~= self then
                        return
                    end
                    context:dispatch(key, event, nil, msg)
                end)
                listeners[listenerKey] = sub
                table.insert(context.subscriptions, sub)
            end
        end
        setmetatable(elementObject, {
            __call = function(self, n)
                return self:GetVar(n)
            end,
            __index = function(self, n)
                local result = components[n] or self:GetElement(n)
                if result then
                    return result
                end
                if n == "children" then
                    return setmetatable({}, {
                        __index = function(_, name)
                            return self:GetElement(name)
                        end,
                    })
                end
            end,
        })
        schedule(merged, elementObject, nil)
        local function register(c, p, apply)
            local object = { vars = {} }
            p.width = p.width or w or 0
            p.height = p.height or h or 0
            p.visible = p.visible == nil and 1 or p.visible
            function object:size()
                return self:getSize()
            end

            function object:getSize()
                return Vector2.new(tonumber(p.width) or 0, tonumber(p.height) or 0)
            end

            function object:absW()
                return self:getSize().X
            end
            function object:absH()
                return self:getSize().Y
            end
            function object:absX()
                return self:GetVar("absX"):GetFloat()
            end
            function object:absY()
                return self:GetVar("absY"):GetFloat()
            end
            function object:GetVar(name)
                if name == "absW" or name == "absH" then
                    return Variable.new(name == "absW" and self:absW() or self:absH())
                end
                if (name == "absX" or name == "absY") and self.gui then
                    local scale = root.AbsoluteSize / Vector2.new(width, height)
                    local pos = self.gui.AbsolutePosition - root.AbsolutePosition
                    return Variable.new(
                        name == "absX" and pos.X / math.max(scale.X, 0.0001)
                            or pos.Y / math.max(scale.Y, 0.0001)
                    )
                end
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
            object.gui = nil
            components[c.attrs.name or c.tag] = object
            schedule(c, elementObject, object)
            return object
        end
        for _, c in ipairs(children) do
            local p = properties(c, vars, width, height)
            local cell
            if c.tag == "swipeComponent" then
                local swipe = Swipe.new(p)
                local component
                local function publish()
                    p.offset = swipe.offset
                    if component.vars.offset then
                        component.vars.offset.value = swipe.offset
                    end
                    if component.vars.scrollTarget then
                        component.vars.scrollTarget.value = p.scrollTarget
                    end
                end
                component = register(c, p, function(property, value)
                    if property == "offset" and tonumber(value) then
                        swipe:setScrollOffset(tonumber(value))
                        publish()
                    end
                end)
                function component:listenToTouches(touch)
                    swipe.touch = touch
                    for _, entry in touchComponents do
                        local targetFrame = frameByObject[touch]
                        if
                            entry.object == touch
                            or entry.owner == touch
                            or (targetFrame and entry.object.gui:IsDescendantOf(targetFrame))
                        then
                            entry.listened = true
                            entry.redraw()
                        end
                    end
                end
                function component:scrollOffset()
                    return swipe.offset
                end
                function component:setScrollOffset(value)
                    swipe:setScrollOffset(value)
                    publish()
                end
                function component:setScrollSize(value)
                    swipe:setScrollSize(value)
                    if self.vars.scrollSize then
                        self.vars.scrollSize.value = p.scrollSize
                    end
                    publish()
                end
                function component:scrollSize()
                    return tonumber(p.scrollSize) or 0
                end
                function component:setWindowSize(value)
                    self:GetVar("windowSize"):SetFloat(math.max(0, value))
                end
                table.insert(swipes, {
                    state = swipe,
                    object = component,
                    owner = elementObject,
                    key = key,
                    frame = frame,
                    publish = publish,
                })
            elseif
                c.tag == "spriteSheetComponent"
                or c.tag == "ninesliceComponent"
                or c.tag == "spriteComponent"
                or c.tag == "animSpriteComponent"
            then
                local animatedSprite = c.tag == "animSpriteComponent"
                local function resolveAtlasCell()
                    if animatedSprite then
                        local frames = resources:animationFrames(p.sheetName, p.spriteName)
                        p.frameCount = math.max(1, #frames)
                        local index = math.clamp(
                            math.floor(tonumber(p.frame) or 0),
                            0,
                            p.frameCount - 1
                        ) + 1
                        return frames[index] and resources:cell(p.sheetName, frames[index])
                    end
                    return resources:cell(p.sheetName, p.spriteName)
                end
                if p.sheetName and p.spriteName then
                    cell = resolveAtlasCell()
                elseif p.spriteName then
                    local path = p.spriteName
                    if not string.match(path, "%.[%w]+$") then
                        path = path .. ".png"
                    end
                    cell = resources:raw(path)
                end
                local componentSize = attr(child(c, "size"))
                local componentPosition = attr(child(c, "position"))
                local componentOrientation = attr(child(c, "orientation"))
                local componentWidth = val(
                    p.width or componentSize.width or componentSize.w,
                    width,
                    height,
                    cell and (cell.ow or cell.w) or 0
                )
                local componentHeight = val(
                    p.height or componentSize.height or componentSize.h,
                    width,
                    height,
                    cell and (cell.oh or cell.h) or 0
                )
                local priority = (actions.zOffset or 0)
                    + 100
                    - math.clamp(tonumber(orientation.priority) or 0, -50, 50)
                    - math.clamp(tonumber(componentOrientation.priority) or 0, -10, 10)
                local sprite
                local slice

                if c.tag == "ninesliceComponent" then
                    slice = NineSlice.new(frame, resources, cell, {
                        left = tonumber(p.leftWidth) or 0,
                        right = tonumber(p.rightWidth) or 0,
                        top = tonumber(p.topHeight) or 0,
                        bottom = tonumber(p.bottomHeight) or 0,
                    }, componentWidth, componentHeight, priority)
                else
                    sprite = Sprite.new(frame, resources)
                    sprite:setCell(cell)
                end

                local visual = slice and slice.gui or sprite.gui
                table.insert(visuals, visual)

                if size.dependentOnComponent == c.attrs.name or (not w and componentWidth > 0) then
                    w = componentWidth
                end
                if size.dependentOnComponent == c.attrs.name or (not h and componentHeight > 0) then
                    h = componentHeight
                end
                p.width, p.height = componentWidth, componentHeight

                local function resolveCell()
                    if p.sheetName and p.spriteName then
                        local current = resolveAtlasCell()
                        if
                            current
                            and (p.useOffsets == 0 or p.useOffsets == false or p.useOffsets == "0")
                        then
                            current = table.clone(current)
                            current.ox, current.oy = 0, 0
                            current.ow, current.oh = current.w, current.h
                        end
                        return current
                    end
                    if p.spriteName then
                        local path = p.spriteName
                        if not path:match("%.[%w]+$") then
                            path ..= ".png"
                        end
                        return resources:raw(path)
                    end
                end

                local component
                local function redraw()
                    local currentCell = resolveCell()
                    local visible = p.visible ~= 0 and p.visible ~= false
                    local color = Color3.new(
                        tonumber(p.red) or 1,
                        tonumber(p.green) or 1,
                        tonumber(p.blue) or 1
                    )
                    local visualWidth = tonumber(p.width) or componentWidth
                    local visualHeight = tonumber(p.height) or componentHeight
                    -- XML onInit often sets the atlas name only after registration.
                    -- A zero initial extent must then resolve to the native cell size.
                    if currentCell and not slice then
                        if visualWidth <= 0 then
                            visualWidth = currentCell.ow or currentCell.w
                            p.width = visualWidth
                            if component and component.vars.width then
                                component.vars.width.value = visualWidth
                            end
                        end
                        if visualHeight <= 0 then
                            visualHeight = currentCell.oh or currentCell.h
                            p.height = visualHeight
                            if component and component.vars.height then
                                component.vars.height.value = visualHeight
                            end
                        end
                        if size.dependentOnComponent == c.attrs.name then
                            w, h = visualWidth, visualHeight
                            frame.Size = UDim2.fromOffset(w, h)
                            dimensions[frame] = Vector2.new(w, h)
                            context.dirty = true
                        end
                    end
                    local a = anchor(componentPosition.hAnchor, componentPosition.vAnchor)
                    local b = anchor(componentOrientation.hAnchor, componentOrientation.vAnchor)
                    local x = (w or visualWidth) * a.X
                        - visualWidth * b.X
                        + (
                            tonumber(p.xOffset)
                            or val(componentOrientation.xOffset, width, height, 0)
                        )
                    local y = (h or visualHeight) * a.Y
                        - visualHeight * b.Y
                        + (
                            tonumber(p.yOffset)
                            or val(componentOrientation.yOffset, width, height, 0)
                        )
                    if slice then
                        slice.border = {
                            left = tonumber(p.leftWidth) or 0,
                            right = tonumber(p.rightWidth) or 0,
                            top = tonumber(p.topHeight) or 0,
                            bottom = tonumber(p.bottomHeight) or 0,
                        }
                        slice:setCell(currentCell)
                        slice:resize(visualWidth, visualHeight)
                        slice.gui.Position = UDim2.fromOffset(x, y)
                        slice:setColor(color)
                        slice:setVisible(visible)
                    elseif currentCell then
                        local scale = tonumber(p.size) or 1
                        local sx = visualWidth / (currentCell.ow or currentCell.w) * scale
                        local sy = visualHeight / (currentCell.oh or currentCell.h) * scale
                        local cellToDraw = currentCell
                        if p.maskWidth ~= nil or p.maskHeight ~= nil then
                            local maskWidth = tonumber(p.maskWidth) or visualWidth
                            local maskHeight = tonumber(p.maskHeight) or visualHeight
                            cellToDraw = resources:clipCell(
                                currentCell,
                                0,
                                0,
                                maskWidth / math.max(math.abs(sx), 0.0001),
                                maskHeight / math.max(math.abs(sy), 0.0001)
                            )
                        end
                        if p.barFraction ~= nil and cellToDraw then
                            local fraction = math.clamp(tonumber(p.barFraction) or 0, 0, 1)
                            local fullW, fullH =
                                currentCell.ow or currentCell.w, currentCell.oh or currentCell.h
                            if p.barHorizontal == false then
                                cellToDraw = resources:clipCell(
                                    cellToDraw,
                                    0,
                                    fullH * (1 - fraction),
                                    fullW,
                                    fullH * fraction
                                )
                            else
                                cellToDraw =
                                    resources:clipCell(cellToDraw, 0, 0, fullW * fraction, fullH)
                            end
                        end
                        if not sprite:setCell(cellToDraw) then
                            return
                        end
                        sprite:pose(
                            x,
                            y,
                            sx,
                            sy,
                            math.deg(tonumber(p.rotation) or 0),
                            visible and (tonumber(p.alpha) or 1) or 0,
                            priority,
                            color
                        )
                    elseif sprite then
                        sprite:setCell(nil)
                    end
                end

                component = register(c, p, function(propertyName, value)
                    if propertyName == "width" or propertyName == "height" then
                        if size.dependentOnComponent == c.attrs.name then
                            if propertyName == "width" then
                                w = tonumber(value) or w
                            else
                                h = tonumber(value) or h
                            end
                            frame.Size = UDim2.fromOffset(w or width, h or height)
                            dimensions[frame] = Vector2.new(w or width, h or height)
                            context.dirty = true
                        end
                    end
                    redraw()
                end)

                function component:setSize(newSize)
                    self("width"):SetFloat(newSize.X)
                    if newSize.Y > 0 then
                        self("height"):SetFloat(newSize.Y)
                    end
                end

                component.gui = visual
                redraw()
                if animatedSprite then
                    local elapsed = 0
                    table.insert(spriteTicks, function(dt)
                        if
                            not visual.Parent or not (p.playing == true or tonumber(p.playing) == 1)
                        then
                            return
                        end
                        elapsed += dt * math.clamp(tonumber(p.fps) or 24, 1, 120)
                        local advance = math.floor(elapsed)
                        elapsed -= advance
                        if advance == 0 then
                            return
                        end
                        local count = p.frameCount or 1
                        local frameNumber = (tonumber(p.frame) or 0) + advance
                        if p.looping == true or tonumber(p.looping) == 1 then
                            frameNumber %= count
                        elseif frameNumber >= count then
                            frameNumber = count - 1
                            component:GetVar("playing"):SetBool(false)
                        end
                        component:GetVar("frame"):SetInt(frameNumber)
                        if component.vars.frameCount then
                            component.vars.frameCount.value = p.frameCount
                        end
                    end)
                end
            elseif c.tag == "textComponent" then
                local label = Instance.new("TextLabel")
                label.Name = c.attrs.name or "Text"
                label.BackgroundTransparency = 1
                label.Font = Enum.Font.SourceSans
                label.Text = localization:getText(tostring(p.text or ""))
                label.TextColor3 =
                    Color3.new(tonumber(p.red) or 1, tonumber(p.green) or 1, tonumber(p.blue) or 1)
                label.TextSize = math.max(10, math.floor(20 * (tonumber(p.size) or 1)))
                local textSize = attr(child(c, "size"))
                local textWidth = val(textSize.w or textSize.width, width, height, w or 180)
                local textHeight = val(textSize.h or textSize.height, width, height, h or 30)
                p.width = p.width or textWidth
                p.height = p.height or textHeight
                label.Size = UDim2.fromOffset(p.width, p.height)
                label.ZIndex = (actions.zOffset or 0) + 160
                label.Parent = frame
                local bitmap
                local textPosition = attr(child(c, "position"))
                local textOrientation = attr(child(c, "orientation"))
                local function redraw()
                    local font = (resources.data.fonts or {})[p.font or ""]
                    label.Text = localization:getText(tostring(p.text or ""))
                    label.Size = UDim2.fromOffset(
                        tonumber(p.width) or textWidth,
                        tonumber(p.height) or textHeight
                    )
                    local textW, textH =
                        tonumber(p.width) or textWidth, tonumber(p.height) or textHeight
                    local pa = anchor(textPosition.hAnchor, textPosition.vAnchor)
                    local oa = anchor(textOrientation.hAnchor, textOrientation.vAnchor)
                    local x = (w or textW) * pa.X
                        - textW * oa.X
                        + (tonumber(p.xOffset) or val(textOrientation.xOffset, width, height, 0))
                    local y = (h or textH) * pa.Y
                        - textH * oa.Y
                        + (tonumber(p.yOffset) or val(textOrientation.yOffset, width, height, 0))
                    label.Position = UDim2.fromOffset(x, y)
                    local alpha = math.clamp(tonumber(p.alpha) or 1, 0, 1)
                    label.TextTransparency = 1 - alpha
                    label.TextSize = math.max(
                        1,
                        math.floor((tonumber(p.pixelSize) or 20) * (tonumber(p.size) or 1))
                    )
                    label.TextWrapped = tonumber(p.multiline) == 1 or p.multiline == true
                    label.TextScaled = tonumber(p.autoScale) == 1 or p.autoScale == true
                    label.TextTruncate = Enum.TextTruncate.None
                    label.TextYAlignment = (p.verticalCenter == 1 or p.verticalCenter == true)
                            and Enum.TextYAlignment.Center
                        or Enum.TextYAlignment.Top
                    label.TextXAlignment = p.alignment == 0 and Enum.TextXAlignment.Left
                        or p.alignment == 2 and Enum.TextXAlignment.Right
                        or Enum.TextXAlignment.Center
                    if font and resources:image(font.image) ~= "" then
                        if bitmap and bitmap.font ~= font then
                            bitmap:destroy()
                            bitmap = nil
                        end
                        if not bitmap then
                            bitmap = BitmapFont.new(frame, resources, font)
                        end
                        bitmap:draw(
                            label.Text,
                            tonumber(p.width) and p.width > 0 and p.width or w or 180,
                            tonumber(p.height) and p.height > 0 and p.height or h or 30,
                            tonumber(p.size) or 1,
                            label.TextWrapped,
                            label.TextScaled,
                            p.alignment == 0 and "LEFT" or p.alignment == 2 and "RIGHT" or "CENTER",
                            label.TextColor3,
                            label.ZIndex,
                            alpha,
                            p.verticalCenter == 1 or p.verticalCenter == true
                        )
                        bitmap.root.Position = label.Position
                        bitmap.root.Size = label.Size
                        bitmap.root.ClipsDescendants = p.clipText == 1 or p.clipText == true
                        bitmap.root.Visible = p.visible ~= 0 and p.visible ~= false
                        label.Visible = false
                    else
                        if bitmap then
                            bitmap.root.Visible = false
                        end
                        label.Visible = p.visible ~= 0 and p.visible ~= false
                    end
                end
                local textComponent = register(c, p, function(name, value)
                    if
                        name == "text"
                        or name == "size"
                        or name == "font"
                        or name == "alignment"
                        or name == "width"
                        or name == "height"
                        or name == "xOffset"
                        or name == "yOffset"
                        or name == "alpha"
                        or name == "multiline"
                        or name == "autoScale"
                        or name == "verticalCenter"
                        or name == "clipText"
                        or name == "pixelSize"
                    then
                        redraw()
                    elseif name == "visible" then
                        redraw()
                    elseif name == "red" or name == "green" or name == "blue" then
                        label.TextColor3 = Color3.new(
                            tonumber(p.red) or 1,
                            tonumber(p.green) or 1,
                            tonumber(p.blue) or 1
                        )
                        redraw()
                    end
                end)
                function textComponent:setSize(newSize)
                    self("width"):SetFloat(newSize.X)
                    if newSize.Y > 0 then
                        self("height"):SetFloat(newSize.Y)
                    end
                end
                textComponent.gui = label
                w = w or textWidth
                h = h or textHeight
                redraw()
            elseif c.tag == "aeComponent" then
                local group = (resources.data.animations or {})[p.animationName or ""]
                local comp = group and group[p.animation or ""]
                if comp then
                    local anim = require(script.Parent.AEAnim).new(frame, resources, comp, group)
                    anim.z = (actions.zOffset or 0)
                        + 100
                        - math.clamp(tonumber(orientation.priority) or 0, -50, 50)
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
        if isBar then
            updateBar = function()
                local fraction = math.clamp(tonumber(elementProps.percent) or 0, 0, 1)
                local horizontal = elementProps.horizontal ~= false
                    and tonumber(elementProps.horizontal) ~= 0
                local fill = components.Sprite or components.AnimSprite
                if fill then
                    fill:GetVar("barHorizontal"):SetBool(horizontal)
                    fill:GetVar("barFraction"):SetFloat(fraction)
                end
                if isSlider then
                    local peg = components.Peg
                    if peg then
                        local pegSize = peg:getSize()
                        if horizontal then
                            peg:GetVar("xOffset"):SetFloat((w or width) * fraction - pegSize.X / 2)
                        else
                            peg:GetVar("yOffset")
                                :SetFloat((h or height) * (1 - fraction) - pegSize.Y / 2)
                        end
                    end
                end
            end
            updateBar()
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
            size = size,
        }
        if
            position.relativeTo
            and position.relativeTo ~= "SCREEN"
            and position.relativeTo ~= "PARENT"
            and position.relativeTo ~= "element:parent()"
            and position.relativeTo ~= "element:name()"
            and not string.match(position.relativeTo, '^element:parent%(%)%["[^"]+"%]')
        then
            table.insert(context.unresolved, position.relativeTo)
        end
        if isSlider then
            local touchFound = false
            for _, c in children do
                touchFound = touchFound or c.tag == "touchComponent"
            end
            if not touchFound then
                table.insert(children, { tag = "touchComponent", attrs = { name = "SliderTouch" } })
            end
        end
        for _, c in ipairs(children) do
            if
                c.tag == "element"
                or c.tag == "template"
                or c.tag == "barElement"
                or c.tag == "sliderElement"
            then
                element(c, frame, vars, key .. "/")
            elseif c.tag == "touchComponent" then
                local button = Instance.new("TextButton")
                button.Name = c.attrs.name or "Touch"
                button.Text = ""
                button.BackgroundTransparency = 1
                button.Size = UDim2.fromScale(1, 1)
                button.ZIndex = (actions.zOffset or 0)
                    + 100
                    - math.clamp(tonumber(orientation.priority) or 0, -50, 50)
                    + 12
                button.Parent = frame
                local action = actions[key] or actions[name]
                local hasEvent, hasDrag = false, false
                for _, e in ipairs(c.children or {}) do
                    if e.tag == "event" and e.attrs.name:match("^onTouch") then
                        hasEvent = true
                        hasDrag = hasDrag or e.attrs.name == "onTouchDrag"
                    end
                end
                local p = properties(c, vars, width, height)
                local touchEntry = { owner = elementObject }
                local function redrawTouch()
                    local active = (action ~= nil or hasEvent or touchEntry.listened or isSlider)
                        and p.enabled ~= 0
                        and p.enabled ~= false
                    button.Active = active
                    button.Interactable = active
                    button.Visible = active
                    local w0, h0 = tonumber(p.width), tonumber(p.height)
                    button.Size = UDim2.new(
                        w0 and w0 > 0 and 0 or 1,
                        w0 and w0 > 0 and w0 or 0,
                        h0 and h0 > 0 and 0 or 1,
                        h0 and h0 > 0 and h0 or 0
                    )
                    button.Position =
                        UDim2.fromOffset(tonumber(p.xOffset) or 0, tonumber(p.yOffset) or 0)
                end
                local component = register(c, p, function()
                    redrawTouch()
                end)
                component.gui = button
                function component:setSize(newSize)
                    p.width, p.height = newSize.X, newSize.Y
                    redrawTouch()
                end
                touchEntry.object, touchEntry.redraw = component, redrawTouch
                table.insert(touchComponents, touchEntry)
                redrawTouch()
                do
                    local activeInput, previous, moveConnection, endConnection
                    local activeSwipes = {}
                    local function coordinate(entry, position)
                        local scale = root.AbsoluteSize / Vector2.new(width, height)
                        local vertical = tonumber(entry.state.properties.direction or 1) == 1
                        return vertical and position.Y / math.max(scale.Y, 0.0001)
                            or position.X / math.max(scale.X, 0.0001)
                    end
                    local function finishSwipes(cancelled)
                        local moved = false
                        for _, entry in activeSwipes do
                            moved = entry.state:finish(activeInput, cancelled) or moved
                            context:dispatch(entry.key, "EndScroll", entry.object)
                        end
                        table.clear(activeSwipes)
                        return moved
                    end
                    local function showPressed(pressed)
                        if components.UpSprite then
                            components.UpSprite("visible"):SetInt(pressed and 0 or 1)
                        end
                        if components.DownSprite then
                            components.DownSprite("visible"):SetInt(pressed and 1 or 0)
                        end
                    end
                    local function dispatchPointer(event, position)
                        local screen = Vector2.new(position.X, position.Y)
                        local scale = root.AbsoluteSize / Vector2.new(width, height)
                        scale = Vector2.new(math.max(scale.X, 0.0001), math.max(scale.Y, 0.0001))
                        local absolute = (screen - root.AbsolutePosition) / scale
                        local relative = (screen - button.AbsolutePosition) / scale
                        local delta = previous and (screen - previous) / scale or Vector2.zero
                        previous = screen
                        if isSlider and (event == "onTouchDown" or event == "onTouchDrag") then
                            local extent = frame.AbsoluteSize
                            local localPoint = screen - frame.AbsolutePosition
                            local horizontal = elementProps.horizontal ~= false
                                and tonumber(elementProps.horizontal) ~= 0
                            local fraction = horizontal and localPoint.X / math.max(extent.X, 1)
                                or 1 - localPoint.Y / math.max(extent.Y, 1)
                            elementObject:GetVar("percent"):SetFloat(math.clamp(fraction, 0, 1))
                            context:dispatch(key, "onPercentChange", nil)
                        end
                        context:dispatch(
                            key,
                            event,
                            component,
                            absolute.X,
                            absolute.Y,
                            relative.X,
                            relative.Y,
                            delta.X,
                            delta.Y
                        )
                    end
                    local function cleanup()
                        activeInput = nil
                        previous = nil
                        if moveConnection then
                            moveConnection:Disconnect()
                            moveConnection = nil
                        end
                        if endConnection then
                            endConnection:Disconnect()
                            endConnection = nil
                        end
                    end
                    button.Destroying:Connect(function()
                        finishSwipes(true)
                        cleanup()
                    end)
                    button.InputBegan:Connect(function(input)
                        if not button.Active or activeInput then
                            return
                        end
                        if
                            input.UserInputType ~= Enum.UserInputType.MouseButton1
                            and input.UserInputType ~= Enum.UserInputType.Touch
                        then
                            return
                        end
                        activeInput = input
                        for _, entry in swipes do
                            local target = entry.state.touch
                            local targetFrame = target and frameByObject[target]
                            if
                                (
                                    target == component
                                    or target == elementObject
                                    or (targetFrame and button:IsDescendantOf(targetFrame))
                                )
                                and entry.state:start(input, coordinate(entry, input.Position))
                            then
                                table.insert(activeSwipes, entry)
                                context:dispatch(entry.key, "StartScroll", entry.object)
                            end
                        end
                        component:GetVar("downInside"):SetBool(true)
                        component:GetVar("suppressClick"):SetBool(false)
                        dispatchPointer("onTouchDown", input.Position)
                        if not button.Parent then
                            cleanup()
                            return
                        end
                        showPressed(true)
                        moveConnection = UserInputService.InputChanged:Connect(function(changed)
                            if not activeInput or not button.Active then
                                return
                            end
                            if
                                changed == activeInput
                                or (
                                    activeInput.UserInputType == Enum.UserInputType.MouseButton1
                                    and changed.UserInputType
                                        == Enum.UserInputType.MouseMovement
                                )
                            then
                                for _, entry in activeSwipes do
                                    entry.state:drag(
                                        activeInput,
                                        coordinate(entry, changed.Position)
                                    )
                                    entry.publish()
                                end
                                dispatchPointer("onTouchDrag", changed.Position)
                            end
                        end)
                        endConnection = UserInputService.InputEnded:Connect(function(ended)
                            if ended ~= activeInput then
                                return
                            end
                            local pos = Vector2.new(ended.Position.X, ended.Position.Y)
                            local origin, extent = button.AbsolutePosition, button.AbsoluteSize
                            local inside = pos.X >= origin.X
                                and pos.Y >= origin.Y
                                and pos.X < origin.X + extent.X
                                and pos.Y < origin.Y + extent.Y
                            local cancelled = ended.UserInputState == Enum.UserInputState.Cancel
                            local moved = finishSwipes(cancelled)
                            local clicked = not cancelled and not moved and button.Active and inside
                            component:GetVar("suppressClick"):SetBool(moved)
                            component:GetVar("downInside"):SetBool(clicked)
                            if clicked and button.Parent then
                                if action then
                                    action(context, key, component)
                                else
                                    dispatchPointer("onTouchUp", ended.Position)
                                end
                            end
                            if button.Parent then
                                component:GetVar("downInside"):SetBool(false)
                                showPressed(false)
                                dispatchPointer(
                                    cancelled and "onTouchCancel" or "onTouchRelease",
                                    ended.Position
                                )
                            end
                            cleanup()
                        end)
                    end)
                    -- Keyboard/gamepad activation is independent of pointer gestures.
                    button.Activated:Connect(function(input)
                        if not button.Active or activeInput then
                            return
                        end
                        if
                            input
                            and (
                                input.UserInputType == Enum.UserInputType.MouseButton1
                                or input.UserInputType == Enum.UserInputType.Touch
                            )
                        then
                            return
                        end
                        if action then
                            action(context, key, component)
                        else
                            local center = button.AbsolutePosition + button.AbsoluteSize / 2
                            dispatchPointer("onTouchUp", center)
                            previous = nil
                        end
                    end)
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
    -- The XML menu itself is a script receiver, not just a list of elements.
    local rootObject = { vars = {} }
    context.elementObjects[""] = rootObject
    frameByObject[rootObject] = container
    function rootObject:GetElement(name)
        return context.elementObjects[name]
    end
    function rootObject:GetReceiver()
        return self
    end
    function rootObject:root()
        return context
    end
    function rootObject:name()
        return ""
    end
    function rootObject:getSize()
        return Vector2.new(width, height)
    end
    function rootObject:GetVar(name)
        if not self.vars[name] then
            self.vars[name] = Variable.new(0)
        end
        return self.vars[name]
    end
    function rootObject:DoStoredScript(name, ...)
        context:dispatch("", name, nil, ...)
    end
    local rootListeners = {}
    function rootObject:SetupGenericListener(bus, message, event)
        if bus == self then
            bus = context.bus
        end
        if not bus or not bus.listen then
            return
        end
        local listenerKey = message .. ":" .. event
        if rootListeners[listenerKey] then
            return
        end
        local sub = bus:listen(message, function(msg)
            if type(msg) == "table" and msg.receiver and msg.receiver ~= self then
                return
            end
            context:dispatch("", event, nil, msg)
        end)
        rootListeners[listenerKey] = sub
        table.insert(context.subscriptions, sub)
    end
    setmetatable(rootObject, {
        __index = function(self, name)
            return self:GetElement(name)
        end,
        __call = function(self, name)
            return self:GetVar(name)
        end,
    })
    for _, node in ipairs(definition.children or {}) do
        if (node.tag == "event" or node.tag == "function") and node.attrs and node.attrs.name then
            local entry = { element = rootObject, event = node, key = "", variables = {} }
            table.insert(pending, entry)
            local eventKey = ":" .. node.attrs.name
            pendingByKey[eventKey] = pendingByKey[eventKey] or {}
            table.insert(pendingByKey[eventKey], entry)
        end
    end
    for _, n in ipairs(definition.children or {}) do
        if
            n.tag == "element"
            or n.tag == "template"
            or n.tag == "barElement"
            or n.tag == "sliderElement"
        then
            element(n, container, {}, "")
        end
    end
    local solved = {}
    local solving = {}
    local function solve(frame)
        if solved[frame] then
            return
        end
        if solving[frame] then
            return
        end
        solving[frame] = true
        local l = layout[frame]
        if not l then
            return
        end
        local sizeReference = l.size and l.size.dependentOnElement
        if sizeReference and sizeReference ~= "element:name()" then
            local targetName = sizeReference:match('^element%["([^"]+)"%]') or sizeReference
            local target = context.elements[l.prefix .. targetName]
                or context.elements[l.key .. "/" .. targetName]
            if target and target ~= frame then
                solve(target)
                local targetSize = dimensions[target]
                if targetSize then
                    local componentName = l.size.dependentOnComponent
                    local targetObject = context.elementObjects[l.prefix .. targetName]
                        or context.elementObjects[l.key .. "/" .. targetName]
                    local component = targetObject
                        and componentName
                        and targetObject:GetComponent(componentName)
                    if component then
                        targetSize = component:getSize()
                    end
                    dimensions[frame] = targetSize
                    frame.Size = UDim2.fromOffset(targetSize.X, targetSize.Y)
                end
            end
        end
        local reference = l.position.relativeTo
        local sibling = reference
            and (
                string.match(reference, '^element:parent%(%)%["([^"]+)"%]')
                or string.match(reference, '^element%["([^"]+)"%]')
                or (
                    reference ~= "SCREEN"
                    and reference ~= "PARENT"
                    and reference ~= "element:parent()"
                    and reference ~= "element:name()"
                    and reference:match("^[%w_%-]+$")
                )
            )
        if sibling then
            local target = context.elements[l.prefix .. sibling]
                or context.elements[l.key .. "/" .. sibling]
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
        solving[frame] = nil
        solved[frame] = true
    end
    function context:solve()
        table.clear(solved)
        table.clear(solving)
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
    function context:GetElement(name)
        return self.elementObjects[name]
    end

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
            menu = context,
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
            show = function(object)
                object("visible"):SetInt(1)
            end,
            hide = function(object)
                object("visible"):SetInt(0)
            end,
            Vector2 = Vector2.new,
            playSoundFx = function(path)
                soundEngine:play(path)
            end,
            lua_sys = {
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
                MenuTextComponent_TEXT_LEFT_ALIGNED = 0,
                MenuTextComponent_TEXT_HCENTER_ALIGNED = 1,
                MenuTextComponent_TEXT_RIGHT_ALIGNED = 2,
                playMP3 = function(path, loops)
                    soundEngine:playMP3(path, loops)
                end,
                stopMP3 = function()
                    soundEngine:stopMP3()
                end,
            },
            math = {
                floor = math.floor,
                ceil = math.ceil,
                min = math.min,
                max = math.max,
                abs = math.abs,
                sin = math.sin,
                cos = math.cos,
                sqrt = math.sqrt,
                pi = math.pi,
                fmod = math.fmod,
                pow = function(x, y)
                    return x ^ y
                end,
                mod = math.fmod,
            },
            tonumber = tonumber,
            tostring = tostring,
            select = select,
            type = type,
            time = (...),
            dt = (...),
            tick = (...),
            localize = function(k)
                return localization:getText(k)
            end,
        }
        local arguments = table.pack(...)
        local argumentIndex = 1
        for parameter in (e.attrs.params or ""):gmatch("[%w_]+") do
            if parameter ~= "element" and parameter ~= "component" then
                env[parameter] = arguments[argumentIndex]
                argumentIndex += 1
            end
        end
        for k, v in pairs(actions.environment or {}) do
            env[k] = v
        end
        if not entry.source then
            entry.source = substitute(e.text or "", entry.variables or {})
        end
        local unsupported = MenuScript.run(entry.source, env, scriptGlobals)
        local eventKey = entry.key .. ":" .. e.attrs.name
        if #unsupported > 0 then
            context.unsupported = context.unsupported or {}
            context.unsupported[eventKey] = unsupported
        elseif context.unsupported then
            context.unsupported[eventKey] = nil
        end
    end
    local depth = 0
    function context:dispatch(elementPath, event, component, ...)
        if destroyed or depth >= 16 then
            return
        end
        depth += 1
        for _, entry in ipairs(table.clone(pendingByKey[elementPath .. ":" .. event] or {})) do
            if component == nil or component == entry.component then
                local ok, err = pcall(run, entry, ...)
                if not ok then
                    context.unsupported = context.unsupported or {}
                    context.unsupported[entry.key .. ":" .. event] = { tostring(err) }
                end
            end
        end
        depth -= 1
        if self.dirty then
            self:solve()
        end
    end
    local function initializeEntries(firstIndex)
        local lastIndex = #pending
        for _, eventName in { "onInit", "onPostInit", "onPostSolve", "onShow" } do
            for index = firstIndex, lastIndex do
                local entry = pending[index]
                if entry.event.attrs.name == eventName then
                    run(entry)
                end
            end
            if context.dirty then
                context:solve()
            end
        end
        for index = firstIndex, lastIndex do
            local entry = pending[index]
            if entry.event.attrs.name == "onTick" then
                table.insert(tickEntries, entry)
            end
        end
    end

    function context:addTemplateElement(templateName, instanceName, parentElement)
        if destroyed or templateSequence >= 512 or type(templateName) ~= "string" then
            return nil
        end
        local parentFrame = frameByObject[parentElement]
        if not parentFrame then
            return nil
        end
        local parentLayout = layout[parentFrame]
        if not parentLayout and parentElement ~= rootObject then
            return nil
        end
        local prefix = parentLayout and parentLayout.key .. "/" or ""
        templateSequence += 1
        local name = type(instanceName) == "string" and instanceName ~= "" and instanceName
            or templateName .. tostring(templateSequence)
        local path = prefix .. name
        if self.elementObjects[path] then
            return self.elementObjects[path]
        end
        local firstIndex = #pending + 1
        element(
            { tag = "template", attrs = { type = templateName, name = name }, children = {} },
            parentFrame,
            {},
            prefix
        )
        self:solve()
        initializeEntries(firstIndex)
        if ensureTicker then
            ensureTicker()
        end
        return self.elementObjects[path]
    end

    function context:showPopUp(visible)
        local nextVisible = visible == true or visible == 1
        if container.Visible == nextVisible then
            return
        end
        container.Visible = nextVisible
        local eventName = nextVisible and "onShow" or "onHide"
        for _, entry in table.clone(pending) do
            if entry.event.attrs.name == eventName then
                run(entry)
            end
        end
        if actions.onVisibility then
            actions.onVisibility(container.Visible)
        end
    end

    function context:pushPopUp(name)
        if actions.onPush then
            actions.onPush(name)
        end
    end

    function context:popPopUp()
        if actions.onPop then
            actions.onPop()
        end
    end

    function context:popUpName()
        return actions.menuName or ""
    end

    function context:destroy()
        if destroyed then
            return
        end
        destroyed = true
        if tickConnection then
            tickConnection:Disconnect()
            tickConnection = nil
        end
        for _, sub in self.subscriptions do
            sub:Disconnect()
        end
        for _, anim in self.animations do
            anim:destroy()
        end
        soundEngine:destroy()
        container:Destroy()
    end

    initializeEntries(1)

    ensureTicker = function()
        if
            tickConnection
            or destroyed
            or (#tickEntries == 0 and #swipes == 0 and #spriteTicks == 0)
        then
            return
        end
        tickConnection = FrameScheduler.connect(function(deltaTime)
            if destroyed or not container.Visible then
                return
            end
            local ancestor = container.Parent
            while ancestor and ancestor:IsA("GuiObject") do
                if not ancestor.Visible then
                    return
                end
                ancestor = ancestor.Parent
            end
            for _, tickSprite in spriteTicks do
                tickSprite(deltaTime)
            end
            for _, entry in swipes do
                entry.state:tick(deltaTime)
                entry.publish()
            end
            for _, entry in table.clone(tickEntries) do
                local frame = frameByObject[entry.element]
                if frame and frame.Parent then
                    run(entry, deltaTime)
                end
            end
            if context.dirty then
                context:solve()
            end
        end)
    end

    ensureTicker()
    container.Destroying:Connect(function()
        if not destroyed then
            context:destroy()
        end
    end)
    return context
end
return MenuRedux
