local folder=script.Parent.templatesData
local index={["AnimatedContainer"]="Entry_0",["BattleConfirmPopup"]="Entry_1",["BattleReportMaterial"]="Entry_2",["BlueprintCollection"]="Entry_3",["CheatMenuButton"]="Entry_4",["DebugStartBattleButton"]="Entry_5",["DiceNumber"]="Entry_6",["FastclocksCollection"]="Entry_7",["HudButton"]="Entry_8",["InventoryButton"]="Entry_9",["MapMoveCollection"]="Entry_10",["MaterialCollection"]="Entry_11",["MaterialInstance"]="Entry_12",["MaterialRequirement"]="Entry_13",["MenuTab"]="Entry_14",["MenuTabCurrency"]="Entry_15",["ObjectActionButton"]="Entry_16",["PirateMapQuickTravelButton"]="Entry_17",["QuestButton"]="Entry_18",["SlideInDialog"]="Entry_19",["SlideInDialogVert"]="Entry_20",["SonarCollection"]="Entry_21",["TabbedGoldFrame"]="Entry_22",["TabbedInventoryFrame"]="Entry_23",["TabbedSocialItem"]="Entry_24",["template_achievement"]="Entry_25",["template_achievement_button"]="Entry_26",["template_animbutton"]="Entry_27",["template_animspritebutton"]="Entry_28",["template_button"]="Entry_29",["template_checkbox"]="Entry_30",["template_confirmation_dialog"]="Entry_31",["template_dialogelement"]="Entry_32",["template_fireworkslevelsign"]="Entry_33",["template_flashytext"]="Entry_34",["template_hogitem"]="Entry_35",["template_infotext"]="Entry_36",["template_newspopup"]="Entry_37",["template_option_soundtoggle"]="Entry_38",["template_quest_entry"]="Entry_39",["template_scrolling_text"]="Entry_40",["template_simplesprite"]="Entry_41",["template_soundbutton"]="Entry_42",["template_togglebutton"]="Entry_43",["template_tutorialimage"]="Entry_44",["template_xGrabber"]="Entry_45"}
local function load(entries)
    return setmetatable({}, {__index=function(t,k)
        local name=entries[k]
        if not name then return nil end
        local value=require(folder[name])
        rawset(t,k,value)
        return value
    end})
end
return load(index)
