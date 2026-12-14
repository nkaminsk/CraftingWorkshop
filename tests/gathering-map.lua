-- Exercise the real Gathering row with the Forever world map's open/close events.
local W=dofile("tests/client.lua")
local command=SlashCmdList.CRAFTINGWORKSHOP
C_Map.GetMapInfo=function() end
command("fishing firefin azshara")
local zone=find("Azshara","label").parent
local fishing=zone.entry
local map=CreateFrame("Frame","WorldMapFrame",UIParent)
map:Hide()
local strata="DIALOG"
function W.frame:GetFrameStrata() return strata end
function W.frame:SetFrameStrata(value) strata=value end
local callbacks={}
EventRegistry={}
function EventRegistry:RegisterCallback(event,fn,owner,...)
    local args={...}
    callbacks[event]=function() fn(owner,unpack(args)) end
end
function EventRegistry:UnregisterCallback(event,owner) callbacks[event]=nil end
map:SetScript("OnHide",function()
    if callbacks.WorldMapOnHide then callbacks.WorldMapOnHide() end
end)
local opens,pulses=0,0
function OpenWorldMap(id)
    map:Show()
    map.mapID=id
    opens=opens+1
end
function OpenMapToUserWaypoint()
    OpenWorldMap(lastPin.map)
    pulses=pulses+1
end
InCombatLockdown=function() return true end
zone:click()
assert(opens==0 and not lastPin and strata=="DIALOG","do not request protected panels in combat")
InCombatLockdown=function() return false end
for i=1,5 do
    zone:click()
    local point=(i-1)%4*2+1
    assert(map:IsShown() and map.mapID==1447 and opens==i and pulses==i,"open and highlight each point")
    assert(lastPin.x==zone.entry.points[point] and lastPin.y==zone.entry.points[point+1],"pin order or wrap")
    assert(W.frame:IsShown() and strata=="LOW","Workshop obscured the world map")
    if i~=1 then
        map:Hide()
        assert(strata=="DIALOG" and W.frame.selectedTab==3,"restore Workshop when the map closes")
    end
end

local original=lastPin
local tomPin
TomTom={AddWaypoint=function(_,id,x,y,options)
    tomPin={id=id,x=x,y=y,options=options}
    return tomPin
end}
zone:click()
assert(tomPin and tomPin.options.world and tomPin.id==1447 and tomPin.x==.516 and tomPin.y==.57)
assert(map:IsShown() and map.mapID==1447 and opens==6,"TomTom should open its zone too")
assert(lastPin==original and pulses==5,"never pulse an unrelated native pin")
map:Hide()
command("skinning raptor stranglethorn")
tomPin=nil
find("Stranglethorn Vale","label").parent:click()
assert(map:IsShown() and map.mapID==1434,"open the creature's actual zone")
assert(tomPin and tomPin.id==1434 and tomPin.x==.27 and tomPin.y==.17,"pin the reported raptor area")
assert(lastPin==original and pulses==5,"TomTom keeps the user's existing waypoint")
map:Hide()
command("skinning devilsaur leather")
tomPin=nil
find("Un'Goro Crater","label").parent:click()
assert(map:IsShown() and map.mapID==1449 and not tomPin and lastPin==original and pulses==5,
    "no invented marker for a roaming devilsaur")
map:Hide()

TomTom=nil
OpenMapToUserWaypoint=function() error("unavailable") end
W.pin(fishing)
assert(map:IsShown() and map.mapID==1447,"use plain map opening if highlighting fails")
map:Hide()
local note
W.note=function(message) note=message end
OpenWorldMap=function() end -- The game may refuse a request without raising a Lua error.
W.pin({map=1447})
assert(strata=="DIALOG" and note and note:find("Azshara"),"do not lower Workshop for a hidden map")

-- Vendor rows get a new coordinate pair each time a source list is drawn.
local points=setmetatable({},{__mode="k"})
W.db.shops[8925]={name="Seller",zone="Azshara",map=1447,x=.2,y=.3}
local function visitVendor()
    local row=W.findSources(nil,8925)[1]
    points[row.points]=true
    W.pin(row)
end
visitVendor()
collectgarbage("collect")
assert(not next(points),"single vendor coordinates retained after leaving the row")
print("Passed Gathering map, waypoint, cycling and frame-priority checks.")
