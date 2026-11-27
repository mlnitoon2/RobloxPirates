local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProfileService = require(SSS.PiratesServerModules.ProfileService)
local static = require(RS.StaticData)
local libraries = RS:FindFirstChild("Libraries")
local packageRoot = libraries and libraries:FindFirstChild("PlayerState")
local playerStateModule = packageRoot and packageRoot:FindFirstChild("PlayerStateServer")
local service
local auth = Instance.new("RemoteFunction")
auth.Name = "AuthLogin"
local request = Instance.new("RemoteFunction")
request.Name = "GameRequest"
local authenticated = {}
if playerStateModule and #static.grid_objects > 0 and #static.blueprints > 0 then
    local ok, state = pcall(require, playerStateModule)
    if ok then
        service = ProfileService.new(state, static)
    else
        warn("PlayerState load failed:", state)
    end
end
auth.OnServerInvoke = function(player, username, password)
    if not service then
        return { success = false, message = "Install PlayerState and the static data pack" }
    end
    if
        type(username) ~= "string"
        or type(password) ~= "string"
        or username ~= player.Name
        or password ~= player.Name
    then
        return { success = false, message = "Invalid login" }
    end
    if not service:allow(player) then
        return { success = false, message = "Try again later" }
    end
    if not service:snapshot(player) then
        return { success = false, message = "Player data is loading; try again" }
    end
    authenticated[player] = true
    return { success = true, userId = player.UserId, username = player.Name, displayName = player.DisplayName }
end
request.OnServerInvoke = function(player, cmd, params)
    if not service or not authenticated[player] then
        return { success = false, message = "Not authenticated" }
    end
    return service:request(player, cmd, params)
end
auth.Parent = RS
request.Parent = RS
Players.PlayerRemoving:Connect(function(player)
    authenticated[player] = nil
    if service then
        service:remove(player)
    end
end)
if service then
    Players.PlayerAdded:Connect(function(player)
        service:load(player)
    end)
    for _, player in ipairs(Players:GetPlayers()) do
        task.spawn(function()
            service:load(player)
        end)
    end
end
local smart = RS:FindFirstChild("SmartBlox")
local module = smart and smart:FindFirstChild("SmartBloxServer")
RS:SetAttribute("PiratesSFSAvailable", false)
if not service or not module then
    return
end
local ok, err = pcall(function()
    local Server = require(module)
    local Object = require(smart.Types.SmartBloxObject)
    local Array = require(smart.Types.SmartBloxArray)
    local Event = require(smart.Types.Enums.SmartBloxEvent)
    local function encode(row)
        local o = Object.new()
        for k, v in pairs(row) do
            if type(v) == "number" then
                if v % 1 == 0 and v >= -2147483648 and v <= 2147483647 then
                    o:putInt(k, v)
                else
                    o:putDouble(k, v)
                end
            elseif type(v) == "string" then
                o:putUtfString(k, v)
            elseif type(v) == "boolean" then
                o:putBool(k, v)
            end
        end
        return o
    end
    local function array(rows)
        local a = Array.new()
        for _, r in ipairs(rows) do
            a:addSFSObject(encode(r))
        end
        return a
    end
    local function snapshot(player, data)
        local o = Object.new()
        o:putLong("user_id", player.UserId)
        o:putUtfString("display_name", data.display_name)
        o:putInt("safe", data.world.safe and 1 or 0)
        local rafts, materials, blueprints = Array.new(), Array.new(), Array.new()
        for _, r in ipairs(data.rafts) do
            local row = encode({
                user_raft_id = r.user_raft_id,
                raft = r.raft_id,
                pos_x = r.pos_x,
                pos_y = r.pos_y,
                current_bp = r.current_bp,
                state = r.state,
            })
            local parts = Array.new()
            for _, p in ipairs(r.components) do
                parts:addSFSObject(
                    encode({
                        user_raft_component_id = p.user_raft_component_id,
                        component = p.component_id,
                        current_bp = p.current_bp,
                        flipped = p.flipped,
                        state = p.state,
                        time_remaining_secs = math.max(0, (p.finish_at or 0) - os.time()),
                        pos_x = p.pos_x,
                        pos_y = p.pos_y,
                    })
                )
            end
            row:putSFSArray("components", parts)
            rafts:addSFSObject(row)
        end
        for k, v in pairs(data.materials) do
            materials:addSFSObject(encode({ material = tonumber(k), amount = v }))
        end
        for _, v in ipairs(data.blueprints) do
            blueprints:addSFSObject(encode({ blueprint = v }))
        end
        o:putSFSArray("rafts", rafts)
        o:putSFSArray("materials", materials)
        o:putSFSArray("blueprints", blueprints)
        o:putSFSArray("gridObjects", Array.new())
        return o
    end
    Server.Init()
    Server:addRequestHandler(Event.USER_LOGIN, function(player, params)
        return authenticated[player] == true
            and service:snapshot(player) ~= nil
            and params:getUtfString("username") == player.Name
            and params:getUtfString("password") == player.Name
    end)
    Server:addRequestHandler("gs_player", function(user)
        local data = service:snapshot(user.Player)
        if authenticated[user.Player] and data and service:allow(user.Player) then
            return snapshot(user.Player, data)
        end
        return encode({ success = false, message = "Not authenticated or rate limited" })
    end)
    local libs = {
        lib_go_data = { "grid_objects", "gridobject_data" },
        lib_bp_data = { "blueprints", "blueprint_data" },
        lib_mat_data = { "materials", "material_data" },
        lib_store_item_data = { "store_items", "store_item_data" },
        lib_zone_data = { "zones", "zone_data" },
        lib_discovery_data = { "discoveries", "discovery_data" },
    }
    for command, entry in pairs(libs) do
        Server:addRequestHandler(command, function(user)
            if not authenticated[user.Player] or not service:allow(user.Player) then
                return encode({ success = false })
            end
            local o = Object.new()
            o:putSFSArray(entry[2], array(static[entry[1]]))
            return o
        end)
    end
    local commands = {
        "gs_build_add",
        "gs_build_update",
        "gs_build_remove",
        "gs_build_repair",
        "gs_build_complete",
        "gs_use_clock",
        "dive_start",
        "dive_collect",
        "purchase_item",
        "zone_goto",
        "gs_map_move",
        "gs_quest_read",
        "set_auto_safe_enabled",
        "discovery_goto",
        "daring_advance",
    }
    for _, cmd in ipairs(commands) do
        Server:addRequestHandler(cmd, function(user, params)
            if not authenticated[user.Player] then
                return encode({ success = false, message = "Not authenticated" })
            end
            local p = {}
            for _, key in ipairs(params:getKeys()) do
                p[key] = params:getInt(key)
                if p[key] == nil then
                    p[key] = params:getBool(key)
                end
                if p[key] == nil then
                    p[key] = params:getUtfString(key)
                end
            end
            local result = service:request(user.Player, cmd, p)
            -- Native client consumes PlayerState replication; original SFS response
            -- payloads beyond the snapshot still require full protocol reconstruction.
            return encode({ success = result.success, message = result.message or "" })
        end)
    end
end)
RS:SetAttribute("PiratesSFSAvailable", ok)
if not ok then
    warn("SmartBlox initialization failed:", err)
end
