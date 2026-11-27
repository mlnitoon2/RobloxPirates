local Variable = {}
Variable.__index = Variable

function Variable.new(value, changed)
    return setmetatable({ value = value, changed = changed }, Variable)
end

function Variable:Set(value)
    if self.value == value then
        return
    end
    self.value = value
    if self.changed then
        self.changed(value)
    end
end

function Variable:SetString(v)
    self:Set(tostring(v))
end

function Variable:SetFloat(v)
    self:Set(tonumber(v) or 0)
end

function Variable:SetInt(v)
    self:Set(math.floor(tonumber(v) or 0))
end

function Variable:SetBool(value)
    self:Set(value == true or value == 1)
end

function Variable:GetBool()
    return self.value ~= nil and self.value ~= false and self.value ~= 0
end

function Variable:GetString()
    return tostring(self.value or "")
end

function Variable:GetFloat()
    return tonumber(self.value) or 0
end

function Variable:GetInt()
    return math.floor(self:GetFloat())
end
return Variable
