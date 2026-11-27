local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local sessions={}
local auth=Instance.new("RemoteFunction")
auth.Name="AuthLogin"
auth.OnServerInvoke=function(player,username,password)
    -- Roblox authenticates the RemoteFunction caller. Username/password are
    -- legacy protocol placeholders only; never accept them as proof of identity.
    if type(username)~="string" or type(password)~="string" or username~=player.Name or password~=player.Name then
        return {success=false,message="Invalid login"}
    end
    if not sessions[player.UserId] then
        sessions[player.UserId]={userId=player.UserId,username=player.Name,displayName=player.DisplayName}
    end
    local s=sessions[player.UserId]
    return {success=true,userId=s.userId,username=s.username,displayName=s.displayName}
end
auth.Parent=RS
Players.PlayerRemoving:Connect(function(player) sessions[player.UserId]=nil end)
local packageRoot=RS:FindFirstChild("SmartBlox")
local module=packageRoot and packageRoot:FindFirstChild("SmartBloxServer")
if not module then
    RS:SetAttribute("PiratesSFSAvailable",false)
    return
end
local ok,err=pcall(function()
    local Server=require(module)
    local Object=require(packageRoot.Types.SmartBloxObject)
    local Array=require(packageRoot.Types.SmartBloxArray)
    local Event=require(packageRoot.Types.Enums.SmartBloxEvent)
    Server.Init()
    Server:addRequestHandler(Event.USER_LOGIN,function(player,params)
        local s=sessions[player.UserId]
        return s~=nil and params:getUtfString("username")==player.Name and params:getUtfString("password")==player.Name
    end)
    -- Original command name and snapshot field shape. Only the fixture core is supplied.
    Server:addRequestHandler("gs_player",function(user,_)
        local s=sessions[user.Player.UserId]
        if not s then return nil end
        local result=Object.new()
        result:putUtfString("display_name",s.displayName)
        local rafts=Array.new()
        local raft=Object.new()
        raft:putInt("user_raft_id",1)
        raft:putInt("raft",1)
        raft:putInt("pos_x",0);raft:putInt("pos_y",0)
        raft:putInt("current_bp",100);raft:putInt("state",0)
        raft:putSFSArray("components",Array.new());rafts:addSFSObject(raft)
        result:putSFSArray("rafts",rafts)
        result:putSFSArray("materials",Array.new())
        result:putSFSArray("blueprints",Array.new())
        return result
    end)
end)
RS:SetAttribute("PiratesSFSAvailable",ok)
if not ok then warn("SmartBlox initialization failed:",err) end
