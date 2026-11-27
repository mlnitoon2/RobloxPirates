local Localization = {}
Localization.__index = Localization

function Localization.hash(s)
    local crc = bit32.bnot(1)
    for i = 1, #s do
        crc = bit32.bxor(crc, string.byte(s, i))
        for _ = 1, 8 do
            crc = bit32.bxor(bit32.rshift(crc, 1), bit32.band(crc, 1) == 1 and 0xedb88320 or 0)
        end
    end
    return bit32.bnot(crc)
end

function Localization.new(strings)
    return setmetatable({ strings = strings or {}, variables = {} }, Localization)
end

function Localization:getRawText(key)
    return self.strings[tostring(Localization.hash(key))] or key
end

function Localization:setVariable(k, v)
    assert(k ~= "")
    self.variables[k] = tostring(v)
end

function Localization:removeVariable(k)
    self.variables[k] = nil
end

function Localization:getText(key)
    local result = self:getRawText(key)
    for k, v in pairs(self.variables) do
        result = result:gsub(k:gsub("(%W)", "%%%1"), function()
            return v
        end)
    end
    return result
end
return Localization
