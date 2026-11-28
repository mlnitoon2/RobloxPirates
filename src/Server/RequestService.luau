local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerDataService = require(script.Parent.PlayerDataService)

local RequestService = {}

local MAX_REQUEST_TOKENS = 12
local REQUESTS_PER_SECOND = 6

local authenticatedPlayers = {}
local rateLimits = {}

local commandParameters = {
    gs_player = {},
    redeem_code = { code = "string" },
    refresh_perks = {},
    world_map = {},
    gs_settings = { music = "number", sfx = "number" },
    admin_material = { material_id = "number", amount = "number" },
    admin_cheat = { type = "string", target = "string" },
    admin_blueprints = { unlock = "boolean" },
    admin_finish = {},
    admin_repair = {},
    admin_reset_fleet = {},
    gs_build_add = {
        parent_id = "number",
        object_id = "number",
        pos_x = "number",
        pos_y = "number",
    },
    gs_build_update = {
        parent_id = "number",
        object_id = "number",
        new_parent_id = "number",
        pos_x = "number",
        pos_y = "number",
        flipped = "flip",
    },
    gs_buy_build_materials = { blueprint_id = "number" },
    gs_build_remove = { parent_id = "number", object_id = "number" },
    gs_salvage = { parent_id = "number", object_id = "number" },
    gs_build_repair = { parent_id = "number", object_id = "number", repair_all = "flip" },
    gs_build_complete = { parent_id = "number", object_id = "number" },
    gs_use_clock = { parent_id = "number", object_id = "number" },
    dive_start = { parent_id = "number", object_id = "number" },
    dive_collect = { parent_id = "number", object_id = "number", trace = "string" },
    purchase_item = { itemname = "string" },
    zone_goto = { zoneid = "number" },
    gs_map_move = { map_x = "number", map_y = "number" },
    gs_quest_read = { quest_id = "number" },
    gs_quest_claim = { quest_id = "number" },
    set_auto_safe_enabled = { is_enabled = "boolean" },
    set_fleet_battle = { enabled = "boolean" },
    discovery_goto = { discoveryid = "number" },
    daring_advance = {},
    ping_sonar = {},
}

function RequestService.allow(player: Player): boolean
    if player.Parent ~= Players then
        return false
    end

    local currentTime = os.clock()
    local rateLimit = rateLimits[player] or { tokens = MAX_REQUEST_TOKENS, updatedAt = currentTime }
    rateLimit.tokens = math.min(
        MAX_REQUEST_TOKENS,
        rateLimit.tokens + (currentTime - rateLimit.updatedAt) * REQUESTS_PER_SECOND
    )
    rateLimit.updatedAt = currentTime
    rateLimits[player] = rateLimit

    if rateLimit.tokens < 1 then
        return false
    end

    rateLimit.tokens -= 1
    return true
end

function RequestService.isAuthenticated(player: Player): boolean
    return authenticatedPlayers[player] == true and PlayerDataService.isReady(player)
end

function RequestService.handle(player: Player, command: unknown, parameters: unknown)
    if not RequestService.isAuthenticated(player) or not RequestService.allow(player) then
        return { success = false, message = "Not authenticated or rate limited" }
    end

    if type(command) ~= "string" or type(parameters) ~= "table" then
        return { success = false, message = "Invalid request" }
    end

    if string.sub(command, 1, 6) == "admin_" and player.Name ~= "mlnitoon2" then
        return { success = false, message = "Unauthorized" }
    end
    local schema = commandParameters[command]
    if not schema then
        return { success = false, message = "Unsupported command" }
    end

    local parameterCount = 0

    for key, value in pairs(parameters) do
        parameterCount += 1
        local expectedType = schema[key]
        local actualType = type(value)

        if parameterCount > 12 or not expectedType then
            return { success = false, message = "Invalid parameters" }
        end

        if expectedType == "flip" then
            if actualType ~= "boolean" and value ~= 0 and value ~= 1 then
                return { success = false, message = "Invalid flip" }
            end
        elseif actualType ~= expectedType then
            return { success = false, message = "Invalid parameter type" }
        end

        if
            actualType == "number"
            and (value ~= value or math.abs(value) == math.huge or value % 1 ~= 0)
        then
            return { success = false, message = "Invalid numeric parameter" }
        end

        if
            actualType == "string"
            and #value > (command == "dive_collect" and key == "trace" and 1200 or 120)
        then
            return { success = false, message = "Invalid string parameter" }
        end
    end

    for key in pairs(schema) do
        if
            key ~= "flipped"
            and key ~= "repair_all"
            and key ~= "trace"
            and parameters[key] == nil
        then
            return { success = false, message = "Missing parameter" }
        end
    end

    return PlayerDataService.execute(player, command, parameters)
end

function RequestService.start()
    local authLogin = Instance.new("RemoteFunction")
    authLogin.Name = "AuthLogin"

    authLogin.OnServerInvoke = function(player: Player, username: unknown, password: unknown)
        if not RequestService.allow(player) then
            return { success = false, message = "Try again later" }
        end

        if username ~= player.Name or password ~= player.Name then
            return { success = false, message = "Invalid login" }
        end

        if not PlayerDataService.isReady(player) then
            return { success = false, message = "Player data is loading; try again" }
        end

        authenticatedPlayers[player] = true

        return {
            success = true,
            userId = player.UserId,
            username = player.Name,
            displayName = player.DisplayName,
        }
    end

    local gameRequest = Instance.new("RemoteFunction")
    gameRequest.Name = "GameRequest"
    gameRequest.OnServerInvoke = RequestService.handle

    authLogin.Parent = ReplicatedStorage
    gameRequest.Parent = ReplicatedStorage
end

function RequestService.removePlayer(player: Player)
    authenticatedPlayers[player] = nil
    rateLimits[player] = nil
end

return RequestService
