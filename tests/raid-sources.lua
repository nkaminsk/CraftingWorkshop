local W=dofile("tests/client.lua")
W.db.studied.Tailoring=true
W.db.studied.Alchemy=true
C_Map.GetMapInfo=function(id) return {name=W.zoneNames[id]} end

-- The teaching item can bind even when the crafted gear can be sold.
local function checkDrop(r,bound)
    W.db.sources[r.id]="Molten Core"
    assert(W.matchesSearch(r,"barrow deeps") and W.matchesSearch(r,"hyjal summit"),r.name)
    assert(not W.source(r):find("Molten Core"),r.name)
    assert((not not W.boundScroll(r.scroll))==bound,r.name)
    local rows=W.findSources(r,r.scroll)
    assert(#rows==2 and rows[1].map==2482 and rows[2].map==2482,r.name)
    assert(rows[1].detail:find("Barrow Deeps") and rows[2].detail:find("Hyjal Summit"),r.name)
    assert(rows[1].points[1]~=rows[2].points[1],"raid entrances must be distinct")
end
for id=1306520,1306547 do checkDrop(W.byID[id],true) end
checkDrop(W.byID[22797],true)
checkDrop(W.byID[22757],true)
checkDrop(W.byID[22732],false)

W.saveBrowseSnapshot({[279317]=1,[18257]=2000,[18253]=10000,[10286]=100,
    [13464]=100,[13463]=100,[18256]=100},7)
W.show(nil,"Rime-encrusted Boots")
local right=find("Add to plan","Button").parent
assert(right.payback:GetText():find("pickup"),"ignore prices for a bound pattern")
right.source.parent:click()
local first=find("Set waypoint","Button")
first:click()
assert(lastPin.map==2482 and lastPin.x==.6887 and lastPin.y==.6247)
local second=find("Hyjal Summit entrance","label").parent.waypoint
second:click()
assert(lastPin.map==2482 and lastPin.x==.8981 and lastPin.y==.3268)
local title
TomTom={AddWaypoint=function(_,map,x,y,options) title=options.title end}
first:click()
assert(title:find("Barrow Deeps"),"name the destination when both entrances share a map")
second:click()
assert(title:find("Hyjal Summit"))
W.show(nil,"Major Rejuvenation Potion")
assert(right.payback:GetText():find("pays back"),"the tradable potion recipe still has payback")
print("Passed Hyjal raid recipe sources, entrance pins and bound versus tradable scroll prices.")
