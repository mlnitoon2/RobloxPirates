local folder=script.Parent.TemplatesData
local result={}
for key,name in pairs({["HudButton"]="Entry_HudButton",["AnimatedContainer"]="Entry_AnimatedContainer",["BattleConfirmPopup"]="Entry_BattleConfirmPopup",["MaterialCollection"]="Entry_MaterialCollection"}) do result[key]=require(folder[name]) end
return result
