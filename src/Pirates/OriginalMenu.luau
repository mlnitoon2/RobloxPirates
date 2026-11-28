local OriginalMenu = {}

function OriginalMenu.copy(node)
    local out = table.clone(node)
    out.attrs = table.clone(node.attrs or {})
    out.props = table.clone(node.props or {})
    out.children = {}
    for _, child in node.children or {} do
        if child.tag ~= "event" and child.tag ~= "function" then
            table.insert(out.children, OriginalMenu.copy(child))
        end
    end
    return out
end

function OriginalMenu.child(node, name)
    for _, child in node.children or {} do
        if child.attrs and child.attrs.name == name then
            return child
        end
    end
    error("Original XML node missing: " .. name)
end

function OriginalMenu.tag(node, tag)
    for _, child in node.children or {} do
        if child.tag == tag then
            return child
        end
    end
end

function OriginalMenu.setSize(node, w, h)
    local size = OriginalMenu.tag(node, "size")
    if not size then
        size = { tag = "size", attrs = {}, children = {} }
        table.insert(node.children, size)
    end
    size.attrs = { w = tostring(w), h = tostring(h) }
end

function OriginalMenu.expand(node, template)
    node.tag = "element"
    for _, entry in template.children or {} do
        if
            entry.tag ~= "defaultTemplateVar"
            and entry.tag ~= "event"
            and entry.tag ~= "function"
        then
            local found = false
            for _, existing in node.children do
                if existing.tag == entry.tag and existing.attrs.name == entry.attrs.name then
                    found = true
                    break
                end
            end
            if not found then
                table.insert(node.children, OriginalMenu.copy(entry))
            end
        end
    end
end

function OriginalMenu.requireImage(resources, path)
    assert(resources:image(path) ~= "", "Missing AssetIds entry for " .. path)
end
return OriginalMenu
