local Hydra = require(game:GetService("ReplicatedStorage").Hydra)
local Widgets = require(script.Parent.Widgets)
local Hud = {}
local sheet = "xml_resources/rp_menu.xml"

function Hud.button(parent, resources, name, spriteName, caption, x, y, w, h, callback)
    local button = Widgets.button(parent, name, caption, x, y, w, h, callback)
    local cell = resources:cell(sheet, spriteName)
    if cell and resources:image(cell.image) ~= "" then
        local sprite = Hydra.Sprite.new(parent, resources)
        sprite:setCell(cell)
        local scale = math.min(w / (cell.ow or cell.w), h / (cell.oh or cell.h))
        sprite:pose(
            x + (w - (cell.ow or cell.w) * scale) / 2,
            y + (h - (cell.oh or cell.h) * scale) / 2,
            scale,
            scale,
            0,
            1,
            248
        )
        button.BackgroundTransparency = 1
        button.TextTransparency = 1
    end
    return button
end

function Hud.mount(parent, resources, actions)
    local root = Widgets.frame(parent, "OriginalHud", 0, 0, 640, 400, nil, 240)
    local definition = resources:menu("menus/hud.xml")
    local context
    -- The original full menu tree is mounted only if its required asset is present.
    -- Use the reconstructed C++ HUD icon bindings instead of running unknown game methods.
    if definition and resources:image("gfx/menu/rp_menu.png") ~= "" then
        local bindings = { environment = {} }
        for _, key in ipairs({ "QuestMenu", "MainMenu", "PirateMap", "EventNotification" }) do
            local callback = actions[key]
            if callback then
                bindings[key] = callback
            end
        end
        -- Full XML tree is not yet a layout-verified replacement; keep icon adapter active.
        root:SetAttribute("OriginalMenuAvailable", true)
    end
    Hud.button(
        root,
        resources,
        "QuestMenu",
        "btn_challenges",
        "Quests",
        3,
        4,
        64,
        48,
        actions.QuestMenu or function() end
    )
    Hud.button(
        root,
        resources,
        "MainMenu",
        "btn_mainmenu",
        "Shop",
        3,
        345,
        64,
        48,
        actions.MainMenu
    )
    Hud.button(
        root,
        resources,
        "PirateMap",
        "btn_quicktravel",
        "Map",
        573,
        345,
        64,
        49,
        actions.PirateMap
    )
    Hud.button(
        root,
        resources,
        "EventNotification",
        "btn_toggle",
        "Grid",
        573,
        4,
        64,
        48,
        actions.EventNotification
    )
    return {
        root = root,
        destroy = function()
            if context then
                context:destroy()
            end
            root:Destroy()
        end,
    }
end
return Hud
