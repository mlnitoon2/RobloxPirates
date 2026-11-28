local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)
local Widgets = require(script.Parent.Widgets)
local Hud = require(script.Parent.Hud)

local TitleView = {}

function TitleView.mount(parent, resources, onLogin)
    local root = Widgets.frame(parent, "TitleScreen", 0, 0, 640, 400, nil, 1)
    local status = Widgets.text(root, "LoginStatus", "", 0, 296, 640, 32, 245)

    local busy = false
    local menuContext

    local function start()
        if busy then
            return
        end

        busy = true
        status.Text = "Signing in..."
        local success, message = onLogin()

        if not success and root.Parent then
            status.Text = message or "Login failed"
            busy = false
        end
    end

    local definition = resources:menu("menus/title.xml")
    local titleCell = resources:raw("gfx/menu/title_raft_pirates.png")
    local buttonCell = resources:cell("xml_resources/rp_menu.xml", "btn_set_sail")

    if
        definition
        and titleCell
        and titleCell.w > 0
        and resources:image(titleCell.image) ~= ""
        and buttonCell
        and resources:image(buttonCell.image) ~= ""
    then
        local success, context = pcall(Hydra.MenuRedux.mount, root, resources, definition, {
            ["topElement/Start"] = start,
            Start = start,
            environment = {
                game = {
                    versionNumber = function()
                        return ""
                    end,
                    getPlayerBBBId = function()
                        return tostring(Players.LocalPlayer.UserId)
                    end,
                },
            },
        }, 640, 400)

        if success then
            menuContext = context
            local startComponent = context:GetComponent("topElement/Start", "Touch")
            local spriteComponent = context:GetComponent("topElement/Start", "UpSprite")

            if
                not startComponent
                or not spriteComponent
                or spriteComponent("width"):GetInt() <= 0
            then
                menuContext:destroy()
                menuContext = nil
            end
        end
    end

    if not menuContext then
        local title = Widgets.text(root, "Title", "RAFT PIRATES", 0, 95, 640, 68, 245)
        title.TextSize = 36

        Hud.button(root, resources, "SetSail", "btn_set_sail", "SET SAIL", 230, 240, 180, 48, start)
    end

    return {
        destroy = function()
            if menuContext then
                menuContext:destroy()
                menuContext = nil
            end
            root:Destroy()
        end,
    }
end

return TitleView
