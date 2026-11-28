-- Client protocol/state port. The server determines all dice and damage.
local Battle = {}
Battle.__index = Battle

function Battle.new(send)
    local self = setmetatable({ send = send }, Battle)
    self:reset()
    return self
end

function Battle:reset()
    self.phase = "Idle"
    self.actionGeneration = (self.actionGeneration or 0) + 1
    self.sync = 0
    self.pending = nil
    self.whole = false
    self.boss = false
    self.snapshot = false
    self.attacker = false
    self.positioned = false
    self.needReady = false
    self.rolls = {}
    self.animationRemaining = 0
    self.autoWait = 0
    self.opponentTime = 0
    self.pendingSwap = nil
    self.waitingRetaliation = false
    self.retaliationOffer = false
    self.message = ""
    self.haveOpponent = false
    self.opponent = nil
    self.ownRaft = nil
    self.enemyRaft = nil
    self.swap = false
    self.decline = false
    self.lastResult = nil
    self.resultAttacker = false
    self.resultSequence = 0
    self.ownDamage = {}
    self.enemyDamage = {}
    self.attackPosition = nil
    self.autoAttack = false
    self.allowAutoAttack = true
end

function Battle:action(command, params, withSync)
    if self.pending and command ~= "gs_battle_retreat" then
        return false
    end
    params = params or {}
    if withSync ~= false then
        params.sync_counter = self.sync
    end
    self.pending = command
    self.actionGeneration += 1
    local generation = self.actionGeneration
    if not self.send(command, params) then
        -- A RemoteEvent may acknowledge this action (or replace the match)
        -- before the RemoteFunction returns. Never clear a newer request.
        if self.actionGeneration ~= generation or self.pending ~= command then
            return true
        end
        self.pending = nil
        self.message = "Request failed"
        self.autoAttack = false
        return false
    end
    return true
end

function Battle:encounterResponse(attack)
    if self.phase ~= "Encounter" then
        return false
    end
    self.decline = not attack
    return self:action("gs_encounter_response", { attack = attack }, false)
end

function Battle:position(x, y)
    if
        self.phase ~= "Positioning"
        or not self.haveOpponent
        or not self.attacker
        or self.positioned
    then
        return false
    end
    return self:action("gs_battle_position", { attack_x = x, attack_y = y })
end

function Battle:selectRafts(own, enemy)
    if
        self.phase ~= "Positioning"
        or not self.haveOpponent
        or self.animationRemaining > 0
        or (self.attacker and not self.positioned)
    then
        return false
    end
    return self:action("gs_battle_select_raft", {
        own_raft = own,
    })
end

function Battle:ready(confirm)
    if
        self.phase ~= "Fighting"
        or not self.needReady
        or self.waitingRetaliation
        or self.animationRemaining > 0
        or self.pendingSwap
    then
        return false
    end
    return self:action(
        "gs_battle_client_ready",
        { confirm_swap_stance = confirm == true or self.swap == true }
    )
end

function Battle:dice(count, weaponId, targetId)
    if
        self.phase ~= "Fighting"
        or self.needReady
        or self.animationRemaining > 0
        or self.pendingSwap
        or self.waitingRetaliation
        or count % 1 ~= 0
        or count < 1
        or count > 8
    then
        return false
    end
    local parameters = { [self.attacker and "attack_dice" or "defend_dice"] = count }
    if weaponId then
        parameters.weapon_id = weaponId
    end
    if targetId then
        parameters.target_component_id = targetId
    end
    return self:action(self.attacker and "gs_battle_attack" or "gs_battle_defend", parameters)
end

function Battle:setAutoAttack(enabled)
    self.autoAttack = enabled == true
        and self.phase == "Fighting"
        and self.allowAutoAttack
        and not self.swap
        and not self.pendingSwap
        and not self.waitingRetaliation
    return self.autoAttack
end

function Battle:nextAutoAction(maximum)
    if
        not self.autoAttack
        or self.phase ~= "Fighting"
        or self.pending
        or self.animationRemaining > 0
        or self.autoWait > 0
    then
        return nil
    end
    if self.swap or self.pendingSwap or self.waitingRetaliation or not self.allowAutoAttack then
        self.autoAttack = false
        return nil
    end
    if self.needReady then
        return "ready"
    end
    return "dice", math.clamp(math.floor(maximum), 1, 8)
end

function Battle:retreat()
    if self.phase ~= "Positioning" and self.phase ~= "Fighting" and self.phase ~= "Desynced" then
        return false
    end
    return self:action("gs_battle_retreat")
end

function Battle:plunder()
    if self.phase ~= "Over" then
        return false
    end
    return self:action("gs_battle_plunder", {}, false)
end

function Battle:swapStance()
    local packet = self.pendingSwap
    self.pendingSwap = nil
    if not packet then
        return
    end
    if packet.sync_counter ~= self.sync then
        self.phase = "Desynced"
        self.pending = nil
        self.message = "Battle out of sync"
        return
    end
    self.autoAttack = false
    self.sync += 1
    self.attacker = packet.attacker == true
    self.needReady = true
    self.swap = packet.retaliation_offer ~= true or packet.can_retaliate == true
    self.waitingRetaliation = packet.retaliation_offer == true and not self.swap
    self.retaliationOffer = packet.retaliation_offer == true and self.swap
    if self.phase == "Positioning" then
        self.positioned = not self.attacker
    end
end

function Battle:tick(dt)
    local elapsed = math.max(0, dt)
    self.autoWait = math.max(0, self.autoWait - math.max(0, elapsed - self.animationRemaining))
    self.animationRemaining = math.max(0, self.animationRemaining - elapsed)
    if self.pendingSwap and not self.pending and self.animationRemaining == 0 then
        self:swapStance()
    end
end

function Battle:handle(command, p)
    if command == "gs_encounter" then
        if self.phase == "Idle" then
            self:reset()
            self.phase = "Encounter"
            self.message = p.opponent_name and ("Challenge from " .. p.opponent_name) or ""
        end
        return true
    end
    if command == "gs_start_battle" then
        self:reset()
        self.attacker = p.attacker == true
        self.whole = p.whole_fleet == true
        self.boss = p.boss == true
        self.snapshot = p.snapshot == true
        self.phase = "Starting"
        return true
    end
    if self.phase == "Idle" then
        return false
    end
    if command == "gs_error" then
        self.autoAttack = false
        self.message = p.message or "Request failed"
        self.pending = nil
        return true
    end
    if command == "gs_opponent" then
        if self.phase == "Starting" or self.phase == "Positioning" then
            self.haveOpponent = true
            self.opponent = p
            self.phase = "Positioning"
            self.pending = nil
        end
        return true
    end
    if command == "gs_battle_opponent_time" then
        self.opponentTime = math.max(0, p.opponent_time or 0)
        return true
    end
    if command == "gs_encounter_response" and self.phase == "Encounter" then
        if self.decline then
            self:reset()
        else
            self.phase = "Starting"
            self.pending = nil
        end
        return true
    end
    if command == "gs_battle_retreat" or command == "gs_battle_plunder" then
        self:reset()
        return true
    end
    if command == "gs_battle_over" then
        self.phase = "Over"
        self.autoAttack = false
        self.pending = nil
        self.pendingSwap = nil
        self.lastResult = p
        return true
    end
    local valid = {
        gs_battle_position = true,
        gs_battle_select_raft = true,
        gs_battle_attack = true,
        gs_battle_defend = true,
        gs_battle_client_ready = true,
        gs_swap_stance = true,
    }
    if not valid[command] then
        return false
    end
    if self.phase == "Over" or self.phase == "Desynced" then
        return true
    end
    if p.sync_counter ~= nil and p.sync_counter ~= self.sync then
        if p.sync_counter < self.sync then
            return true
        end
        self.phase = "Desynced"
        self.pending = nil
        self.message = "Battle out of sync"
        return true
    end
    if command == "gs_battle_position" and self.phase == "Positioning" then
        if p.attack_position_okay then
            self.positioned = true
            self.attackPosition = { x = p.attack_x, y = p.attack_y }
            self.sync += 1
        else
            self.message = "Position rejected"
        end
    elseif command == "gs_battle_select_raft" and self.phase == "Positioning" then
        if p.attack_raft and p.defend_raft then
            self.ownRaft = self.attacker and p.attack_raft or p.defend_raft
            self.enemyRaft = self.attacker and p.defend_raft or p.attack_raft
        end
        self.sync += 1
        self.phase = "Fighting"
        self.needReady = true
    elseif
        (command == "gs_battle_attack" or command == "gs_battle_defend")
        and self.phase == "Fighting"
        and p.sync_counter ~= nil
        and p.results
    then
        self.rolls = {}
        for _, r in ipairs(p.results) do
            if
                r.attack_roll
                and r.defense_roll
                and r.attack_roll >= 1
                and r.attack_roll <= 6
                and r.defense_roll >= 1
                and r.defense_roll <= 6
            then
                table.insert(self.rolls, r)
                if #self.rolls >= 8 then
                    break
                end
            end
        end
        self.lastResult = p
        self.resultAttacker = self.attacker
        self.resultSequence += 1
        self.animationRemaining = #self.rolls > 0 and 2.5 or 0
        self.autoWait = 1.75
        self.sync += 1
        self.needReady = true
    elseif
        command == "gs_battle_client_ready"
        and (self.pending == command or p.retaliation_confirmed == true)
    then
        self.needReady = false
        self.waitingRetaliation = false
        self.retaliationOffer = false
        self.swap = false
        self.allowAutoAttack = p.allowAutoAttack_ ~= false and p.allow_auto_attack ~= false
        if not self.allowAutoAttack then
            self.autoAttack = false
        end
    elseif command == "gs_swap_stance" and p.sync_counter ~= nil then
        self.pendingSwap = p
        if p.retaliation_offer then
            self.pending = nil
            self.autoAttack = false
            -- Advance protocol state immediately. The playback timer still gates
            -- input, but a faster opponent may confirm before our animation ends.
            self:swapStance()
        end
    end
    if
        self.pending == command
        or (
            (command == "gs_battle_attack" or command == "gs_battle_defend")
            and (self.pending == "gs_battle_attack" or self.pending == "gs_battle_defend")
        )
    then
        self.pending = nil
    end
    return true
end
return Battle
