local folder=script.Parent.MenusData
local result={}
for key,name in pairs({["menus/swap_stance_popup.xml"]="Entry_swap_stance_popup",["menus/title.xml"]="Entry_title",["menus/loading.xml"]="Entry_loading",["menus/battle_positioning_hud.xml"]="Entry_battle_positioning_hud",["menus/battle_over_popup.xml"]="Entry_battle_over_popup",["menus/piratemap_travel.xml"]="Entry_piratemap_travel",["menus/dive_denied_popup.xml"]="Entry_dive_denied_popup"}) do result[key]=require(folder[name]) end
return result
