local BitmapFont = {}
BitmapFont.__index = BitmapFont

function BitmapFont.new(parent, resources, font)
    local root = Instance.new("Frame")
    root.BackgroundTransparency = 1
    root.Size = UDim2.fromScale(1, 1)
    root.Parent = parent
    return setmetatable(
        { root = root, resources = resources, font = font, labels = {} },
        BitmapFont
    )
end

local function layout(font, text, width, height, scale, multiline, autoScale)
    scale = math.max(0.001, scale or 1)
    local chars = {}
    for _, cp in utf8.codes(text) do
        table.insert(chars, cp)
    end
    local lines = { { width = 0, glyphs = {} } }
    local function glyph(cp)
        return font.glyphs[tostring(cp)] or font.glyphs["63"]
    end
    local function advance(cp)
        if cp == 32 or cp == 9 then
            return font.space * (cp == 9 and 4 or 1)
        end
        local g = glyph(cp)
        return g and math.max(0, g.advance or (g.w + font.spacing)) or font.space
    end
    local function newLine()
        table.insert(lines, { width = 0, glyphs = {} })
    end
    local limit = multiline and width > 0 and width / scale or math.huge
    for index, cp in ipairs(chars) do
        if cp == 13 then
            continue
        end
        if cp == 10 then
            if multiline then
                newLine()
                continue
            else
                cp = 32
            end
        end
        local line = lines[#lines]
        if
            cp ~= 32
            and cp ~= 9
            and (
                index == 1
                or chars[index - 1] == 32
                or chars[index - 1] == 10
                or chars[index - 1] == 9
            )
        then
            local word = 0
            for j = index, #chars do
                local c = chars[j]
                if c == 32 or c == 9 or c == 10 then
                    break
                end
                word += advance(c)
            end
            if line.width > 0 and line.width + word > limit then
                newLine()
                line = lines[#lines]
            end
        end
        local w = advance(cp)
        if line.width > 0 and line.width + w > limit then
            newLine()
            line = lines[#lines]
            if cp == 32 or cp == 9 then
                continue
            end
        end
        if cp ~= 32 and cp ~= 9 then
            local g = glyph(cp)
            if g then
                table.insert(line.glyphs, { g = g, x = line.width })
            end
        end
        line.width += w
    end
    local maxWidth = 0
    for _, line in ipairs(lines) do
        local last = line.glyphs[#line.glyphs]
        if last then
            line.width = math.max(line.width, last.x + last.g.w)
        end
        maxWidth = math.max(maxWidth, line.width)
    end
    local totalHeight = #lines * font.height
    if autoScale then
        if maxWidth > 0 and width > 0 then
            scale = math.min(scale, width / maxWidth)
        end
        if totalHeight > 0 and height > 0 then
            scale = math.min(scale, height / totalHeight)
        end
    end
    return lines, maxWidth, totalHeight, scale
end

function BitmapFont.measure(font, text, width, height, scale, multiline, autoScale)
    local _, w, h, s = layout(font, text, width, height, scale, multiline, autoScale)
    return w * s, h * s
end

function BitmapFont:draw(
    text,
    width,
    height,
    scale,
    multiline,
    autoScale,
    alignment,
    color,
    z,
    alpha,
    verticalCenter
)
    local font = self.font
    local lines, maxWidth, totalHeight
    lines, maxWidth, totalHeight, scale =
        layout(font, text, width, height, scale, multiline, autoScale)
    local yOffset = verticalCenter and math.max(0, (height - totalHeight * scale) / 2) or 0
    local index = 0
    local image = self.resources:image(font.image)
    for y, line in ipairs(lines) do
        local offset = alignment == "LEFT" and 0
            or alignment == "RIGHT" and width - line.width * scale
            or (width - line.width * scale) / 2
        for _, entry in ipairs(line.glyphs) do
            index += 1
            local label = self.labels[index]
            if not label then
                label = Instance.new("ImageLabel")
                label.BackgroundTransparency = 1
                label.Parent = self.root
                self.labels[index] = label
            end
            local g = entry.g
            label.Image = image
            label.ImageRectOffset = Vector2.new(g.x, g.y)
            label.ImageRectSize = Vector2.new(g.w, font.height)
            label.Position =
                UDim2.fromOffset(offset + entry.x * scale, yOffset + (y - 1) * font.height * scale)
            label.Size = UDim2.fromOffset(g.w * scale, font.height * scale)
            label.ZIndex = z or 1
            label.ImageColor3 = color or Color3.new(1, 1, 1)
            label.ImageTransparency = 1 - math.clamp(alpha or 1, 0, 1)
            label.Visible = image ~= ""
        end
    end
    for i = index + 1, #self.labels do
        self.labels[i].Visible = false
    end
    return maxWidth * scale, totalHeight * scale
end

function BitmapFont:destroy()
    self.root:Destroy()
end
return BitmapFont
