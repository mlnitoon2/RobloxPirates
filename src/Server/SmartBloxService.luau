local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StaticData = require(ReplicatedStorage.StaticData)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)
local LegacyPayloads = require(script.Parent.LegacyPayloads)

local SmartBloxService = {}

function SmartBloxService.start()
    local smartBlox = ReplicatedStorage:FindFirstChild("SmartBlox")
    local serverModule = smartBlox and smartBlox:FindFirstChild("SmartBloxServer")
    ReplicatedStorage:SetAttribute("PiratesSFSAvailable", false)
    if not serverModule then
        return
    end
    local ok, err = pcall(function()
        local Server = require(serverModule)
        local Object = require(smartBlox.Types.SmartBloxObject)
        local Array = require(smartBlox.Types.SmartBloxArray)
        local Event = require(smartBlox.Types.Enums.SmartBloxEvent)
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
                    parts:addSFSObject(encode({
                        user_raft_component_id = p.user_raft_component_id,
                        component = p.component_id,
                        current_bp = p.current_bp,
                        flipped = p.flipped,
                        state = p.state,
                        time_remaining_secs = math.max(0, (p.finish_at or 0) - os.time()),
                        pos_x = p.pos_x,
                        pos_y = p.pos_y,
                    }))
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
            return RequestService.isAuthenticated(player)
                and params:getUtfString("username") == player.Name
                and params:getUtfString("password") == player.Name
        end)
        Server:addRequestHandler("gs_player", function(user)
            local data = PlayerDataService.getProfile(user.Player)
            if
                RequestService.isAuthenticated(user.Player)
                and data
                and RequestService.allow(user.Player)
            then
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
                if
                    not RequestService.isAuthenticated(user.Player)
                    or not RequestService.allow(user.Player)
                then
                    return encode({ success = false })
                end
                local o = Object.new()
                o:putSFSArray(entry[2], array(StaticData[entry[1]]))
                return o
            end)
        end
        Server:addRequestHandler("dive_info", function(user, params)
            if
                not RequestService.isAuthenticated(user.Player)
                or not RequestService.allow(user.Player)
            then
                return encode({ success = false, message = "Not authenticated or rate limited" })
            end
            local profile = PlayerDataService.getProfile(user.Player)
            local parentId, objectId = params:getInt("parent_id"), params:getInt("object_id")
            local zone = StaticData.zones[profile.world.zone]
            local row = LegacyPayloads.diveInfo(profile, zone, parentId, objectId, os.time())
            if not row then
                return encode({ success = false, message = "Diving unit not found" })
            end
            local response = encode(row)
            response:putSFSArray("bonus_items", Array.new())
            return response
        end)
        local commands = {
            "gs_build_add",
            "gs_build_update",
            "gs_build_remove",
            "gs_salvage",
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
            "ping_sonar",
        }
        for _, cmd in ipairs(commands) do
            Server:addRequestHandler(cmd, function(user, params)
                if not RequestService.isAuthenticated(user.Player) then
                    return encode({ success = false, message = "Not authenticated" })
                end
                local parameters = {}
                for _, key in ipairs(params:getKeys()) do
                    parameters[key] = params:getInt(key)
                    if parameters[key] == nil then
                        parameters[key] = params:getBool(key)
                    end
                    if parameters[key] == nil then
                        parameters[key] = params:getUtfString(key)
                    end
                end

                -- Original client sends extra display/legacy fields. Prices,
                -- safety status and rewards are always derived by the server.
                local originalObjectType = parameters.object_type
                for _, field in ipairs({
                    "object_type",
                    "dive_bottom",
                    "finish_seventh_dive",
                    "dive_finished",
                    "dive",
                    "safe",
                    "treasure_id",
                    "enemy_id",
                    "usedSonar",
                    "material",
                    "amount",
                    "gold_cost",
                }) do
                    parameters[field] = nil
                end
                if cmd == "gs_build_add" then
                    parameters.new_parent_id = nil
                end
                if parameters.parent_id == nil and originalObjectType == 0 then
                    parameters.parent_id = 0
                end

                local before = PlayerDataService.getProfile(user.Player)
                local result = RequestService.handle(user.Player, cmd, parameters)
                if cmd == "purchase_item" then
                    local after = PlayerDataService.getProfile(user.Player)
                    if before and after then
                        local row, changes = LegacyPayloads.purchase(before, after, result.success)
                        local response = encode(row)
                        response:putSFSArray("materials_changed", array(changes))
                        return response
                    end
                end
                if not result.success then
                    return encode({ success = false, message = result.message or "Request failed" })
                end

                local profile = PlayerDataService.getProfile(user.Player)
                local function findObject(parentId, objectId)
                    for _, raft in profile.rafts do
                        if parentId == 0 and raft.user_raft_id == objectId then
                            return raft
                        end
                        if raft.user_raft_id == parentId then
                            for _, part in raft.components do
                                if part.user_raft_component_id == objectId then
                                    return part
                                end
                            end
                        end
                    end
                end

                local objectType = originalObjectType or (parameters.parent_id == 0 and 0 or 1)

                if cmd == "gs_build_add" then
                    local objectId = result.result.object_id
                    local object = findObject(parameters.parent_id, objectId)
                    local response = Object.new()
                    if object then
                        if parameters.parent_id == 0 then
                            response:putSFSObject(
                                "user_raft",
                                encode({
                                    user_raft_id = objectId,
                                    state = object.state,
                                    current_bp = object.current_bp,
                                })
                            )
                        else
                            response:putSFSObject(
                                "user_raft_component",
                                encode({
                                    user_raft_component_id = objectId,
                                    build_limit_left = 99,
                                    time_remaining_secs = math.max(
                                        0,
                                        (object.finish_at or 0) - os.time()
                                    ),
                                    state = object.state,
                                    current_bp = object.current_bp,
                                })
                            )
                        end
                    end
                    return response
                elseif cmd == "gs_build_remove" or cmd == "gs_salvage" then
                    return encode({
                        object_type = objectType,
                        object_id = parameters.object_id,
                        parent_id = parameters.parent_id,
                    })
                elseif cmd == "gs_build_repair" then
                    local object = findObject(parameters.parent_id, parameters.object_id)
                    local response = encode({
                        object_type = objectType,
                        object_id = parameters.object_id,
                        parent_id = parameters.parent_id,
                        battle_points = object and object.current_bp or 0,
                        state = object and object.state or 0,
                    })
                    response:putSFSArray("children", array(result.result.children or {}))
                    return response
                elseif cmd == "gs_build_complete" or cmd == "gs_use_clock" then
                    return encode({
                        parent_id = parameters.parent_id,
                        object_id = parameters.object_id,
                        object_type = objectType,
                        state = 0,
                        time_remaining_secs = 0,
                    })
                elseif cmd == "dive_start" then
                    local row = LegacyPayloads.diveInfo(
                        profile,
                        StaticData.zones[profile.world.zone],
                        parameters.parent_id,
                        parameters.object_id,
                        os.time()
                    )
                    if not row then
                        return encode({ success = false, message = "Diving unit not found" })
                    end
                    local response = encode(row)
                    response:putSFSArray("bonus_items", Array.new())
                    return response
                elseif cmd == "dive_collect" then
                    local response = encode({ silent = false, bonus = false, diver = true })
                    response:putSFSArray(
                        "materials_changed",
                        array(LegacyPayloads.materialChanges(before, profile))
                    )
                    return response
                elseif cmd == "gs_build_update" then
                    return encode({ success = true })
                elseif cmd == "zone_goto" then
                    return encode({
                        zoneid = profile.world.zone,
                        success = 1,
                        map_x = profile.world.x,
                        map_y = profile.world.y,
                        safe_water = profile.world.safe,
                    })
                elseif cmd == "ping_sonar" then
                    local response = Object.new()
                    response:putSFSArray("infos", array(result.result.infos or {}))
                    return response
                elseif cmd == "daring_advance" then
                    return encode({
                        success = 1,
                        level = profile.daring_level,
                        timeremaining = math.max(0, profile.daring_finish - os.time()),
                        totaltime = 60,
                        liquid = 0,
                    })
                elseif cmd == "discovery_goto" then
                    return encode({ discoveryid = parameters.discoveryid, success = 1 })
                elseif cmd == "set_auto_safe_enabled" then
                    return encode({ is_enabled = parameters.is_enabled })
                end

                return encode({ success = true, revision = result.revision or 0 })
            end)
        end
    end)
    ReplicatedStorage:SetAttribute("PiratesSFSAvailable", ok)
    if not ok then
        warn("SmartBlox initialization failed:", err)
    end
end

return SmartBloxService
