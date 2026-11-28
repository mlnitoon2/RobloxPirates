local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Network = require(script.Parent.Network)
local Player = require(script.Parent.Player)
local Battle = require(script.Parent.BattleModeState)

local GameClient = {}
GameClient.__index = GameClient
local commands = {
    "gs_encounter",
    "gs_start_battle",
    "gs_opponent",
    "gs_error",
    "gs_battle_position",
    "gs_battle_select_raft",
    "gs_battle_attack",
    "gs_battle_defend",
    "gs_battle_client_ready",
    "gs_swap_stance",
    "gs_battle_retreat",
    "gs_battle_over",
    "gs_battle_plunder",
    "gs_encounter_response",
    "gs_battle_opponent_time",
}

local function decodeBattle(o)
    local p = {}
    for _, key in ipairs({
        "sync_counter",
        "attack_x",
        "attack_y",
        "attack_raft",
        "defend_raft",
        "opponent_time",
    }) do
        p[key] = o:getInt(key)
    end
    for _, key in ipairs({ "attacker", "attack_position_okay", "is_boss" }) do
        p[key] = o:getBool(key)
    end
    p.message = o:getUtfString("message")
    local rows = o:getSFSArray("results")
    if rows then
        p.results = {}
        for i = 1, rows:size() do
            local row = rows:getSFSObject(i)
            if row then
                local r = {
                    attack_roll = row:getInt("attack_roll"),
                    defense_roll = row:getInt("defense_roll"),
                }
                local target = row:getSFSObject("target_raft")
                if target then
                    r.target_raft = {
                        user_raft_id = target:getInt("user_raft_id"),
                        current_bp = target:getInt("current_bp"),
                        state = target:getInt("state"),
                    }
                end
                local component = row:getSFSObject("target_component")
                if component then
                    r.target_component = {
                        user_raft = component:getInt("user_raft"),
                        user_raft_component_id = component:getInt("user_raft_component_id"),
                        current_bp = component:getInt("current_bp"),
                        state = component:getInt("state"),
                    }
                end
                table.insert(p.results, r)
            end
        end
    end
    return p
end

function GameClient.new()
    local self = setmetatable({ network = Network.new(), player = Player.new() }, GameClient)
    self.battle = Battle.new(function(cmd, params)
        if self.liveBattle then
            return self:requestLiveBattle(cmd, params)
        end
        if self.nativeBattle then
            return self:requestBattle(cmd, params)
        end
        return self.network:send(cmd, params, function(o)
            if o then
                self:handleBattle(cmd, o)
            end
        end)
    end)
    for _, cmd in ipairs(commands) do
        self.network:on(cmd, function(o)
            self:handleBattle(cmd, o)
        end)
    end
    self.network:on("gs_player", function(o)
        self.player:initWithSFSObject(o)
    end)
    local livePackets = ReplicatedStorage:WaitForChild("LiveBattlePackets", 10)
    if livePackets then
        self.liveConnection = livePackets.OnClientEvent:Connect(function(command, packet)
            if command == "gs_encounter" then
                if self.battle.phase ~= "Idle" then
                    return
                end
                self.liveBattle = true
            elseif command == "gs_live_profile" then
                if self.battle.phase ~= "Idle" and self.battle.phase ~= "Encounter" then
                    return
                end
                self.liveBattle = true
            elseif not self.liveBattle then
                return
            end
            if command == "gs_live_profile" then
                self.player:initWithProfile(packet.player_object)
                return
            end
            if command == "gs_opponent" then
                self.opponent = Player.new()
                self.opponent:initWithProfile(packet.player_object)
            end
            self:handleBattleData(command, packet)
            if self.battle.phase == "Idle" then
                self.liveBattle = false
            end
        end)
    end
    self.update = RunService.Heartbeat:Connect(function(dt)
        self.battle:tick(dt)
    end)
    return self
end

function GameClient:requestLiveBattle(command, parameters)
    local remote = ReplicatedStorage:FindFirstChild("LiveBattleRequest")
    if not remote then
        return false, "Live battle unavailable"
    end

    local ok, response = pcall(function()
        return remote:InvokeServer(command, parameters)
    end)
    if not ok or type(response) ~= "table" or not response.success then
        local message = type(response) == "table" and response.message or "Battle request failed"
        self.battle.message = message
        return false, message
    end

    return true
end

function GameClient:requestBattle(command, parameters)
    local remote = ReplicatedStorage:FindFirstChild("BattleRequest")
    if not remote then
        return false, "Battle service unavailable"
    end

    local success, response = pcall(function()
        return remote:InvokeServer(command, parameters)
    end)

    if not success or type(response) ~= "table" or not response.success then
        local message = type(response) == "table" and response.message or "Battle request failed"
        self.battle.message = message
        return false, message
    end

    for _, packet in response.packets or {} do
        if packet.command == "gs_opponent" then
            self.opponent = Player.new()
            self.opponent:initWithProfile(packet.data.player_object)
        end
        self:handleBattleData(packet.command, packet.data)
    end

    if self.battle.phase == "Idle" then
        self.nativeBattle = false
    end
    return true, response.opponents
end

function GameClient:startSnapshotBattle(userId, ownProfile)
    if self.battle.phase ~= "Idle" or self.liveBattle then
        return false, "Battle already active"
    end
    self.player:initWithProfile(ownProfile)
    self.nativeBattle = true
    local success, message = self:requestBattle("start_battle", { opponentUserId = userId })
    if not success then
        self.nativeBattle = false
    end
    return success, message
end

function GameClient:handleBattle(command, object)
    local p = decodeBattle(object)
    if command == "gs_opponent" then
        local data = object:getSFSObject("player_object")
        if not data then
            self.battle.message = "Missing opponent data"
            return
        end
        local opponent = Player.new()
        opponent:initWithSFSObject(data)
        opponent.playerName = object:getUtfString("opponent_name") or opponent.playerName
        self.opponent = opponent
    end
    self:handleBattleData(command, p)
end

function GameClient:handleBattleData(command, packet)
    local before = self.battle.resultSequence
    self.battle:handle(command, packet)
    if self.battle.resultSequence > before then
        local own = self.player:GetRaftByID(self.battle.ownRaft)
        local enemy = self.opponent and self.opponent:GetRaftByID(self.battle.enemyRaft)
        if not own or not enemy or own.id == enemy.id then
            self.battle.phase = "Desynced"
            self.battle.message = "Ambiguous battle result ownership"
            return
        end
        self.player:HandleBattleOutcome(packet.results)
        self.opponent:HandleBattleOutcome(packet.results)
        if own.state == 2 or enemy.state == 2 then
            self.battle.phase = "Positioning"
            self.battle.needReady = false
            self.battle.autoAttack = false
        end
    end
    if self.battle.phase == "Idle" then
        self.opponent = nil
    end
end

function GameClient:login()
    local ok, message = self.network:login()
    if ok and self.network.status == "connected" then
        self.network:send("gs_player", {}, function(o)
            if o then
                self.player:initWithSFSObject(o)
            end
        end)
    end
    return ok, message
end

function GameClient:destroy()
    self.update:Disconnect()
    if self.liveConnection then
        self.liveConnection:Disconnect()
    end
end
return GameClient
