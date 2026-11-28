--!strict
-- Balanced starter wallet. Existing saved profiles are not overwritten.
local materials: { [string]: number } = {
    ["1"]=20, ["2"]=80, ["3"]=40, ["4"]=300,
    ["5"]=10, ["6"]=5, ["7"]=10, ["8"]=10,
    ["9"]=1, ["10"]=200, ["11"]=0, ["12"]=2,
}
return {
    Pirates = {
        revision = 0,
        battle_receipt = { match_id = "", round = 0, gold = 0 },
        last_live_reward_at = 0,
        display_name = "",
        rafts = {
            {
                user_raft_id = 1,
                raft_id = 1,
                pos_x = -1,
                pos_y = 0,
                current_bp = 1000,
                state = 0,
                components = {},
            },
            {
                user_raft_id = 2,
                raft_id = 41,
                pos_x = 0,
                pos_y = 0,
                current_bp = 1000,
                state = 0,
                components = {
                    {
                        user_raft_component_id = 2,
                        component_id = 3,
                        current_bp = 1000,
                        flipped = 0,
                        time_remaining_secs = 0,
                        state = 0,
                        pos_x = 2,
                        pos_y = 2,
                        finish_at = 0,
                    },
                },
            },
        },
        settings = { music = 100, sfx = 100 },
        materials = materials,
        blueprints = {},
        world = { zone = 1, x = 0, y = 0, safe = true, actions = 100, regen_at = 0 },
        quest_index = 0,
        quest_unread = true,
        active_dives = {} :: { [string]: number },
        next_object_id = 1000,
        daring_level = 0,
        daring_finish = 0,
        daring_remaining = 60,
        daring_paused = true,
        auto_safe = 0,
        loaded_dice = false,
        discoveries = {} :: { number },
    },
}
