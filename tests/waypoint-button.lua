-- Give each reported point a direct action independent of the map window.
local W=dofile("tests/client.lua")
local opens,tracked,notice=0,0
C_Map.GetMapInfo=function() end
C_Map.OpenWorldMap=function() opens=opens+1 end
C_SuperTrack.SetSuperTrackedUserWaypoint=function(on)
    assert(on)
    tracked=tracked+1
end
W.note=function(message) notice=message end
local guide=W.createFieldGuide(UIParent,function() end)
guide:selectMethod("Fishing","Firefin Azshara",true)
local row=guide.zones.rows[1]
local action=row.waypoint
assert(action and action:IsVisible() and action:GetText()=="Set waypoint","missing waypoint button")
assert(action:GetWidth()+row.coords:GetWidth()<=row:GetWidth()-177,"coordinates overlap waypoint")
assert(row.coords:GetText():find("51.6, 46.4",1,true))
local combat=true
InCombatLockdown=function() return combat end
action:click()
assert(not lastPin and opens==0 and notice:find("combat"),"combat should leave the first point intact")
combat=false
action:click()
assert(lastPin.map==1447 and lastPin.x==.516 and lastPin.y==.464 and tracked==1)
assert(opens==0 and notice:find("Azshara"),"mark the point without opening the map")
assert(row.coords:GetText():find("51.6, 57.0",1,true),"show the next point")
row:click()
assert(lastPin.y==.57 and tracked==2 and opens==1,"clicking the zone opens its map and advances the same cursor")
local previous=lastPin
local native=C_Map.SetUserWaypoint
C_Map.SetUserWaypoint=function() return false end
action:click()
assert(previous==lastPin and opens==1 and notice:find("unavailable"),"a rejected pin must not open the map")
C_Map.SetUserWaypoint=native
action:click()
assert(lastPin.y==.684 and opens==1,"retry should not skip a failed point")

guide:selectMethod("Fishing","yellowtail",true)
assert(not action:IsVisible(),"zone-only records have no waypoint")
local old=lastPin
W.setWaypoint(row.entry)
assert(lastPin==old and opens==1,"no action for a zone without coordinates")
row:click()
assert(opens==2 and lastPin==old,"zone-only row still opens its map")
guide:selectMethod("Herbalism","Frilled Lichen",true)
local down=action:GetScript("OnMouseDown")
down(action,"LeftButton")
local before=row.entry
guide.zones:scroll(1)
assert(before~=row.entry,"test fixture must scroll")
action:click()
assert(lastPin==old,"never pin a recycled button's new destination")
down(action,"LeftButton")
guide:draw()
action:click()
local herb=row.entry
assert(lastPin.map==herb.map and lastPin.x==herb.points[1] and lastPin.y==herb.points[2],
       "pin the matching parent herb after a refresh")
local tom
C_Map.CanSetUserWaypointOnMap=function() return false end
guide:draw()
assert(not action:IsVisible(),"native waypoint unavailable")
TomTom={AddWaypoint=function(_,map,x,y,options)
    tom={map=map,x=x,y=y,title=options.title}
    return tom
end}
guide:draw()
assert(action:IsVisible(),"TomTom available on a map without native pins")
action:click()
assert(tom.map==herb.map and tom.title:find(herb.bonus,1,true) and opens==2)
local function source(id,creature)
    for _,entry in ipairs(W.findSources(nil,id)) do
        if entry.title==creature then return entry end
    end
    error("Missing creature "..creature)
end
local boar=source(723,"Goretusk")
assert(W.canWaypoint(boar) and not W.canWaypoint(source(1206,"Son of Arugal")))
W.setWaypoint(boar)
assert(tom.map==1436 and tom.x==boar.points[1] and tom.title:find("Goretusk") and opens==2)
guide.search:SetText("No results here")
assert(not action:IsVisible(),"clearing the selection must hide old buttons")
print("Passed direct waypoint, cycling, map, combat, source, scroll and provider checks.")
