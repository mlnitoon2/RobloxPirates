local folder=script.Parent.TemplatesData
local result={}
for key,name in pairs({["HudButton"]="Entry_HudButton",["AnimatedContainer"]="Entry_AnimatedContainer",["BattleConfirmPopup"]="Entry_BattleConfirmPopup",["MaterialCollection"]="Entry_MaterialCollection"}) do result[key]=require(folder[name]) end
local nativeIndex={["ObjectActionButton"]="Native_ObjectActionButton",["MaterialRequirement"]="Native_MaterialRequirement",["MaterialInstance"]="Native_MaterialInstance",["SlideInDialog"]="Native_SlideInDialog",["SlideInDialogVert"]="Native_SlideInDialogVert",["DiceNumber"]="Native_DiceNumber"}
return setmetatable(result,{__index=function(self,key)
local name=nativeIndex[key] if not name then return nil end
local value=require(folder[name]) rawset(self,key,value) return value
end})
