-- Extracted Rev1.5 tracks from anim_diving_robot.bin; all other animations are in the full conversion bundle.
local function layer(name,order,x,y,ax,ay,duration,keys)
    return {name=name,parent="-1",order=order,type=1,imageIndex=0,path="xml_resources/rp_diving.xml",start=0,endTime=duration,
        keys={anchor={{0,0,ax,ay}},position={{0,0,x,y}},scale={{0,0,100,100}},rotation={{0,0,0}},opacity={{0,0,100}},sprite=keys}}
end
local function comp(name,duration,marker,keys)
    return {name=name,width=50,height=50,duration=duration,marker=marker,layers={
        layer(name=="idle" and "idle" or "end",0,25,28,25,28,duration,keys),
        layer("rope",1,28,-155,17,70,duration,{{0,0,"diving_rope"}}),
        layer("rope",2,28,-15,17,70,duration,{{0,0,"diving_rope"}})
    }}
end
return {["xml_bin/anim_diving_robot.bin"]={
    ["end"]=comp("end",.0333333351,-1,{{0,0,"rp_diving_robot_004"}}),
    idle=comp("idle",.0333333351,-1,{{0,0,"rp_diving_robot_003"}}),
    moving=comp("moving",.266666681,0,{{0,1,"rp_diving_robot_001"},{.13333334,1,"rp_diving_robot_002"}})
}}
