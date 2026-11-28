local Widgets = require(script.Parent.Widgets)

local BattleLobby = {}

function BattleLobby.open(parent, gameClient, playerProfile, onClose)
    local frame =
        Widgets.frame(parent, "BattleLobby", 0, 0, 640, 400, Color3.fromRGB(16, 43, 62), 200)
    local title = Widgets.text(frame, "Title", "Nearby pirates", 0, 8, 640, 35, 240)
    title.TextSize = 20
    local status =
        Widgets.text(frame, "Status", "Choose a pirate to challenge.", 15, 46, 610, 26, 240)
    local list = Instance.new("ScrollingFrame")
    list.BackgroundTransparency = 1
    list.Size = UDim2.fromOffset(600, 260)
    list.Position = UDim2.fromOffset(20, 80)
    list.ZIndex = 215
    list.Parent = frame
    local closed = false
    local busy = false

    local function close()
        if closed then
            return
        end
        closed = true
        frame:Destroy()
        onClose()
    end

    local function refresh()
        if busy or closed then
            return
        end
        busy = true
        local success, opponents = gameClient:requestBattle("list_opponents", {})
        busy = false
        if closed then
            return
        end
        list:ClearAllChildren()
        if not success then
            status.Text = opponents
            return
        end
        list.CanvasSize = UDim2.fromOffset(0, #opponents * 50)
        if #opponents == 0 then
            status.Text = "No eligible pirates in your zone."
        end
        for index, opponent in opponents do
            local y = (index - 1) * 50
            local name = Widgets.text(
                list,
                "Pirate",
                (opponent.vip and "[VIP] " or "")
                    .. opponent.displayName
                    .. (opponent.snapshot and " (Ghost)" or "")
                    .. " • "
                    .. opponent.battlePoints
                    .. " BP",
                0,
                y,
                340,
                44,
                240
            )
            if opponent.vip then
                name.TextColor3 = Color3.fromRGB(255, 220, 55)
            end
            Widgets.button(
                list,
                "Challenge",
                opponent.snapshot and "Fight Ghost" or "Challenge",
                420,
                y + 4,
                160,
                44,
                function()
                    if closed or busy then
                        return
                    end
                    busy = true
                    local moved, message = playerProfile:request(
                        "gs_map_move",
                        { map_x = opponent.mapX, map_y = opponent.mapY }
                    )
                    local accepted = false
                    if moved then
                        if opponent.bot or opponent.snapshot then
                            accepted, message =
                                gameClient:startSnapshotBattle(opponent.userId, playerProfile.data)
                        else
                            accepted, message = gameClient:requestLiveBattle(
                                "invite_battle",
                                { opponentUserId = opponent.userId }
                            )
                        end
                    end
                    busy = false
                    if closed then
                        return
                    end
                    if accepted then
                        close()
                    else
                        status.Text = message
                    end
                end
            )
        end
    end

    Widgets.button(frame, "Refresh", "Refresh", 20, 350, 140, 40, refresh)
    Widgets.button(frame, "Back", "Back", 480, 350, 140, 40, close)
    task.defer(refresh)
    return { close = close }
end

return BattleLobby
