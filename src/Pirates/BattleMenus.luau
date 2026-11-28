local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hydra = require(ReplicatedStorage.Hydra)

local BattleMenus = {}
BattleMenus.__index = BattleMenus

local RESULT_ROOT = "BattleOverPopupTopElement/DialogPopup/children"

function BattleMenus.new(parent, resources, battle)
    local self = setmetatable({
        parent = parent,
        resources = resources,
        battle = battle,
        bus = Hydra.MessageBus.new(),
        stack = Hydra.PopupStack.new(parent, resources, 640, 400, { zOffset = 400 }),
    }, BattleMenus)
    return self
end

function BattleMenus:showPositioning()
    if self.positioning then
        return true
    end
    local definition = self.resources:menu("menus/battle_positioning_hud.xml")
    if not definition or self.resources:image("gfx/menu/scroll_frame.png") == "" then
        return false
    end

    local ok, context = pcall(Hydra.MenuRedux.mount, self.parent, self.resources, definition, {
        zOffset = 300,
        bus = self.bus,
        RetreatButton = function()
            if self.onRetreat then
                self.onRetreat()
            else
                self.battle:retreat()
            end
        end,
        environment = {
            game = {
                engineReceiver = function()
                    return self.bus
                end,
                MsgSimpleRequest = function()
                    return { name = "rp::MsgSimpleRequest" }
                end,
                MsgRequestBattlePlacementState = function()
                    return { name = "rp::MsgRequestBattlePlacementState" }
                end,
            },
        },
    }, 640, 400)

    if not ok then
        return false
    end
    local text = context:GetComponent("InstructionText", "Text")
    local background = context:GetComponent("InstructionText", "Sprite")
    if not text or not background then
        context:destroy()
        return false
    end

    text("width"):SetFloat(400)
    text("height"):SetFloat(32)
    background("width"):SetFloat(430)
    background("height"):SetFloat(50)
    context:solve()
    self.positioning = context
    return true
end

function BattleMenus:setPlacementState(state)
    if not self.positioning then
        return
    end
    local text = self.positioning:GetComponent("InstructionText", "Text")
    local labels = {
        [0] = "Choose attack position",
        [1] = "Choose your own raft",
        [2] = "Confirm your raft",
        [3] = "Invalid attack position",
    }
    self.bus:Send({ name = "rp::MsgBattlePlacementState", state_ = state })
    text("text"):SetString(labels[state] or labels[0])
end

function BattleMenus:hidePositioning()
    if self.positioning then
        self.positioning:destroy()
        self.positioning = nil
    end
end

function BattleMenus:showSwap()
    if self.swap then
        return true
    end
    if self.resources:image("gfx/menu/popup_bg.png") == "" then
        return false
    end

    local function confirm()
        if self.battle:ready(true) then
            self:hideSwap()
        end
    end
    local function decline()
        if self.onRetreat then
            self.onRetreat()
        elseif self.battle:retreat() then
            self:hideSwap()
        end
    end
    local context = self.stack:push("swap_stance_popup", {
        ["aoeu/Dialog/Yes"] = confirm,
        ["aoeu/Dialog/No"] = decline,
    })
    if not context then
        return false
    end

    local text = context:GetComponent("aoeu/Dialog/BattleText", "Text")
    local yes = context:GetComponent("aoeu/Dialog/Yes", "Touch")
    local no = context:GetComponent("aoeu/Dialog/No", "Touch")
    local art = context:GetComponent("aoeu/Dialog/Yes", "UpSprite")
    if not text or not yes or not no or not art or art("width"):GetInt() <= 0 then
        self.stack:pop()
        return false
    end
    text("height"):SetFloat(80)
    text("text"):SetString("BATTLE_SWAP_STANCE_POPUP")
    yes("enabled"):SetInt(1)
    no("enabled"):SetInt(1)
    context:solve()
    self.swap = context
    return true
end

function BattleMenus:hideSwap()
    if not self.swap then
        return
    end
    self.swap = nil
    self.stack:pop()
end

function BattleMenus:showResult()
    if self.result then
        return true
    end
    if self.resources:image("gfx/menu/popup_bg.png") == "" then
        return false
    end

    local function confirm()
        if self.battle.animationRemaining == 0 then
            self.battle:plunder()
        end
    end

    local context = self.stack:push("battle_over_popup", {
        [RESULT_ROOT .. "/Continue"] = confirm,
        ["BattleOverPopupTopElement/bg"] = confirm,
    })
    if not context then
        return false
    end
    local text = context:GetComponent(RESULT_ROOT .. "/BattleOverText", "Text")
    local touch = context:GetComponent(RESULT_ROOT .. "/Continue", "Touch")
    local button = context:GetComponent(RESULT_ROOT .. "/Continue", "UpSprite")
    if not text or not touch or not button or button("width"):GetInt() <= 0 then
        self.stack:pop()
        return false
    end

    local result = self.battle.lastResult or {}
    local title = result.forfeit and "Enemy surrendered!"
        or result.draw and "Draw"
        or result.winner and "Victory!"
        or "Battle over"
    local materials = 0
    for _, amount in result.plunder_materials or {} do
        materials += amount
    end
    if (result.gold_reward or 0) > 0 then
        title ..= "\n+" .. result.gold_reward .. " gold"
    end
    if materials > 0 then
        title ..= "\n+" .. materials .. " materials"
    end
    text("text"):SetString(title)
    local continueText = context:GetComponent(RESULT_ROOT .. "/Continue", "Text")
    if continueText then
        continueText("text"):SetString("Continue")
    end
    touch("enabled"):SetInt(1)
    context:solve()
    self.result = context
    return true
end

function BattleMenus:destroy()
    self:hidePositioning()
    self.swap = nil
    self.stack:destroy()
end

return BattleMenus
