local W=dofile("tests/client.lua")
C_Map.GetMapInfo=function(id) return {name=W.zoneNames[id]} end
local count,seen={Leatherworking=0,Tailoring=0,Blacksmithing=0},{}
for id=273884,273951 do
    local r=assert(W.byProduct[id],"missing crafted armor "..id)[1]
    assert(not seen[r.id] and r.yield==1 and r.skill==300 and r.station)
    seen[r.id]=true
    count[r.job]=count[r.job]+1
    assert(W.skillBands[r.id].yellow==320 and W.skillBands[r.id].gray==330)
    assert(W.recipeCategory(r).id~=0 and W.names[r.scroll])
    local source=W.findSources(r,r.scroll)[1]
    assert(source.map==2482 and source.points[1]==.71 and source.points[2]==.512)
end
assert(count.Leatherworking==32 and count.Tailoring==16 and count.Blacksmithing==20)
local pants=W.byID[1292957]
assert(pants.item==273920 and pants.scroll==273988 and pants.station=="Loom")
W.db.sources[1292957]="Requires Gloves specialization"
assert(W.source(pants):find("Friendly Advice") and not W.source(pants):find("Gloves"))
assert(W.source(W.byID[1292958]):find("Gloves"))
for index,requirement in ipairs({"Friendly Advice","Gloves","Shoulders","Boots"}) do
    local r=W.byID[1299913+index]
    local row=W.findSources(r,r.scroll)[1]
    assert(W.boundScroll(r.scroll) and row.map==2482 and row.points[1]==.71 and row.points[2]==.512,r.name)
    assert(W.source(r):find(requirement),r.name)
end
assert(W.byID[1292945].station=="Master Forge" and W.byID[1292920].station=="Sewing Machine")

-- Same-name raid loot and the bound pattern must never determine the margin.
W.db.studied.Tailoring=true
W.saveBrowseSnapshot({[273920]=200000,[280922]=1,[273988]=1,[274030]=10000,
    [14342]=10000,[14048]=1000,[14341]=5000},7)
local v=W.evaluate(pants)
assert(v.totalSell==200000 and v.materialCost==142000 and v.totalProfit==48000)
local _,shopping,_,_,goals=W.plan(true,{[1292957]=2})
local needed={[274030]=10,[14342]=6,[14048]=44,[14341]=16}
assert(#shopping==4 and #goals==4)
for _,row in ipairs(shopping) do assert(row.count==needed[row.item]) end
for _,row in ipairs(goals) do assert(row.goal==needed[row.item]) end
W.show(nil,pants.name)
local right=find("Add to plan","Button").parent
assert(right.payback:GetText():find("pickup"),"bound pattern must not show AH payback")
right.source.parent:click()
assert(find("Aisarra Nightmeadow","label"):IsVisible() and find("Mount Hyjal","label"):IsVisible())
local pin=find("Set waypoint","Button")
pin:click()
assert(lastPin.map==2482 and lastPin.x==.71 and lastPin.y==.512)
local visit={npc=264797,name="Aisarra Nightmeadow",map=2482,restriction="Requires currency"}
W.db.shops[pants.scroll]=visit
local points=W.findSources(pants,pants.scroll)[1].points
assert(points and points[1]==.71 and points[2]==.512 and not visit.x,"restore missing pin without changing saved visit")
visit.map=1452
assert(not W.findSources(pants,pants.scroll)[1].points,"never reuse a pin in another zone")
visit.map,visit.x,visit.y=2482,.711,.513
assert(W.findSources(pants,pants.scroll)[1].points[1]==.711,"prefer observed seller coordinates")
local pack=W.byID[1293088]
assert(pack.item==274048 and pack.scroll==274049 and pack.skill==125)
assert(W.source(pack):find("Gnomeregan") and W.recipeCategory(pack).id==2518)
assert(W.source(W.byID[1293559]):find("A Useful Concoction"))
assert(W.source(W.byID[1293850]):find("Choice Ammunition"))
for _,id in ipairs({1293559,1293560,1293561,1293562,1293849,1293850}) do
    assert(W.source(W.byID[id]):find("Friendly"),"show the standing for the first quest reward")
end
local enchants={}
for _,r in ipairs(W.catalogExtras.Enchanting) do enchants[r.id]=r end
for _,id in ipairs({1219581,1220623,1219577,1219578}) do
    local r=enchants[id]
    assert(W.source(r):find("Dust to Dust") and W.source(r):find("Friendly") and not W.byID[id])
end
for _,id in ipairs({22749,22750}) do
    local text=W.source(enchants[id])
    assert(text:find("Barrow Deeps") and text:find("Hyjal Summit"))
end
assert(W.source(enchants[23801]):find("Honored") and W.source(enchants[23802]):find("Revered"))
assert(W.source(enchants[23799]):find("unconfirmed"))
for i=1244645,1244648 do
    assert(W.source(W.byID[i]):find("Odd Child") and W.source(W.byID[i]):find("Renferrel"))
end
local water=W.byID[11447]
W.db.sources[11447]="Profession trainer"
assert(water.scroll==288206 and W.source(water):find("Fishing"))
assert(not W.boundScroll(water.scroll) and W.boundScroll(pack.scroll))
assert(W.boundScroll(274277) and W.boundScroll(274390))
assert(W.byID[1262975].scroll==273097 and W.byID[1263071].scroll==273122)
print("Passed 72 Hyjal armor crafts, plan totals, pattern bindings, waypoint and updated recipe sources.")
