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
    local number = type(v) == "boolean" and (v and 1 or 0) or tonumber(v) or 0
    self:Set(math.modf(number))
end

function Variable:SetBool(value)
    self:Set(value == true or value == 1)
end

function Variable:GetBool()
    return self.value ~= nil and self.value ~= false and self.value ~= 0
end

function Variable:GetString()
    return self.value == nil and "" or tostring(self.value)
end

function Variable:GetFloat()
    return type(self.value) == "boolean" and (self.value and 1 or 0) or tonumber(self.value) or 0
end

function Variable:GetInt()
    return math.modf(self:GetFloat())
end

function Variable:IsSet()
    return self.value ~= nil
end
return Variable
