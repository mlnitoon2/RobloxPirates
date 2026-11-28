local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)
local Widgets = require(script.Parent.Widgets)
local Menu = require(script.Parent.OriginalMenu)
local TitleView = {}

function TitleView.mount(parent, resources, onLogin)
    local root = Widgets.frame(parent, "TitleScreen", 0, 0, 640, 400, nil, 1)
    local audio = Hydra.SoundEngine.new(resources)
    audio:playMP3("audio/music/theme.mp3")
    local context, closed, busy = nil, false, false
    local function start()
        if busy or closed then
            return
        end
        busy = true
        audio:play("audio/sfx/menu_button_down.wav")
        local success, message = onLogin()
        if not success and not closed then
            busy = false
            warn("Raft Pirates login:", message)
        end
    end
    local ok, result = xpcall(function()
        local original = assert(resources:menu("menus/title.xml"), "Missing original title.xml")
        local def = Menu.copy(original)
        local top = Menu.child(def, "topElement")
        local bg = Menu.child(top, "bg")
        Menu.setSize(bg, 640, 400)
        Menu.child(bg, "Sprite").props =
            { spriteName = "gfx/menu/menu_overlay", width = 640, height = 400, visible = 0 }
        local logo = Menu.child(top, "TitleImg")
        local cell =
            assert(resources:raw("gfx/menu/title_raft_pirates.png"), "Missing title texture")
        local w, h = cell.ow or cell.w, cell.oh or cell.h
        local scale = math.min(1, 480 / w)
        Menu.setSize(logo, w * scale, h * scale)
        Menu.child(logo, "Sprite").props =
            { spriteName = "gfx/menu/title_raft_pirates", width = w * scale, height = h * scale }
        local version = Menu.child(top, "version")
        version.children = {}
        local button = Menu.child(top, "Start")
        Menu.expand(button, assert(resources.data.templates.HudButton, "Missing HudButton"))
        local art = assert(resources:cell("rp_menu", "btn_set_sail"), "Missing Set Sail sprite")
        local bw, bh = art.ow or art.w, art.oh or art.h
        Menu.setSize(button, bw, bh)
        local pos = Menu.tag(button, "position")
        pos.attrs = { relativeTo = "SCREEN", hAnchor = "HCENTER", vAnchor = "BOTTOM" }
        Menu.tag(button, "orientation").attrs = {
            hAnchor = "HCENTER",
            vAnchor = "BOTTOM",
            xOffset = "0",
            yOffset = "-18",
            priority = "-1",
        }
        for _, entry in button.children do
            if entry.attrs.name == "UpSprite" or entry.attrs.name == "DownSprite" then
                entry.props = {
                    sheetName = "xml_resources/rp_menu.xml",
                    spriteName = "btn_set_sail",
                    width = bw,
                    height = bh,
                    visible = entry.attrs.name == "UpSprite" and 1 or 0,
                }
            elseif entry.attrs.name == "Text" then
                entry.props = {
                    text = "OPENING_SCREEN",
                    font = "rp_font_title",
                    width = bw - 4,
                    height = bh,
                    autoScale = 1,
                    alignment = 1,
                    verticalCenter = 1,
                    size = 0.9,
                }
            elseif entry.attrs.name == "Touch" then
                entry.props = { enabled = 1, width = bw, height = bh }
            end
        end
        return Hydra.MenuRedux.mount(
            root,
            resources,
            def,
            { zOffset = 130, ["topElement/Start"] = start },
            640,
            400
        )
    end, debug.traceback)
    if ok then
        context = result
        print("[Raft Pirates] Mounted original title.xml")
    else
        warn("Original title.xml:", result)
    end
    return {
        destroy = function()
            if closed then
                return
            end
            closed = true
            audio:destroy()
            if context then
                context:destroy()
            end
            root:Destroy()
        end,
    }
end
return TitleView
