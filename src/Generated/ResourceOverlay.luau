-- Atlas cells must remain enumerable for the native numbered-frame lookup.
local Overlay = {}
function Overlay.atlas(primary, secondary)
    local result = table.clone(primary)
    result.cells = {}
    for name, cell in secondary.cells do
        if secondary.image ~= primary.image and not cell.image then
            cell = table.clone(cell)
            cell.image = secondary.image
        end
        result.cells[name] = cell
    end
    for name, cell in primary.cells do
        result.cells[name] = cell
    end
    return result
end
return Overlay
