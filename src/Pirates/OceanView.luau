local OceanView = {}
OceanView.__index = OceanView

function OceanView.new(unit)
    return setmetatable(
        {
            unit = unit or 24,
            offset = Vector2.new(3, 3),
            position = Vector2.new(320, 185),
            zoom = 1,
        },
        OceanView
    )
end

function OceanView:ConvertToView(w)
    return Vector2.new((w.X - w.Y) * self.unit, (w.X + w.Y) * self.unit / 2)
end

function OceanView:ConvertToWorld(v)
    return Vector2.new((v.X / 2 + v.Y) / self.unit, (-v.X / 2 + v.Y) / self.unit)
end

function OceanView:WorldToScreen(w)
    return self.position + self:ConvertToView(w - self.offset) * self.zoom
end

function OceanView:ScreenToWorld(s)
    return self.offset + self:ConvertToWorld((s - self.position) / self.zoom)
end

function OceanView:Pan(delta)
    self.offset -= self:ConvertToWorld(delta / self.zoom)
end

function OceanView:ZoomAt(factor, point)
    local world = self:ScreenToWorld(point)
    self.zoom = math.clamp(self.zoom * factor, 0.5, 2.5)
    self.offset = world - self:ConvertToWorld((point - self.position) / self.zoom)
end
return OceanView
