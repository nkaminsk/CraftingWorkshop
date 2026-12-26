-- Supplies come from individual merchant lists, never a blanket assumption
-- that every trade goods vendor sells every vial.
local W=dofile("tests/client.lua")
local function findSeller(rows,name)
    for _,row in ipairs(rows) do if row.seller==name then return row end end
end
local function source(id,name) return findSeller(W.findSources(nil,id),name) end
local miranda="Quartermaster Miranda Breechlock"
local hasana,lightspark="Argent Quartermaster Hasana","Argent Quartermaster Lightspark"
for _,id in ipairs({17559,23632,23705,23664,23787,23633,23706,23665}) do
    local r=W.byID[id]
    local rank=(id==23633 or id==23706 or id==23665) and "Revered" or "Honored"
    assert(W.boundScroll(r.scroll) and W.source(r):find(rank) and W.matchesSearch(r,"light's hope"),r.name)
    local shared=assert(source(r.scroll,miranda))
    assert(shared.map==1423 and shared.points[1]==.718 and shared.points[2]==.502)
    assert(source(r.scroll,lightspark).map==1422 and not source(r.scroll,hasana))
    assert(not W.vendorPrice(r.scroll),"reputation recipes are not unrestricted supply quotes")
end
local plans=19203
local visit={npc=11536,name=miranda,map=1423,restriction="Requires reputation"}
W.db.shops[plans]=visit
local rows=W.findSources(nil,plans)
assert(#rows==2 and findSeller(rows,miranda).points[1]==.718 and not visit.x,
    "a visit without coordinates must not hide the other vendor or lose the chapel pin")
W.db.shops[plans],W.db.vendorOffers[plans]=nil,nil
local item=8925
assert(source(item,"Edna Mullby"),"no Crystal Vial location on first use")
local ironforge=W.vendorSources(item,1455)
local soolie=ironforge[1]
assert(soolie.seller=="Soolie Berryfizz" and soolie.reported and not soolie.reportDate)
assert(soolie.points[1]==.664 and soolie.points[2]==.547 and not soolie.observed)
local stormwind=W.vendorSources(item,1453)
assert(stormwind[1].reportDate and stormwind[1].reported)
local lastCity
for _,shop in ipairs(stormwind) do
    if shop.city then lastCity=shop end
end
assert(lastCity.seller==soolie.seller,"undated reports sort after dated reports in other cities")
assert(not source(18256,"Edna Mullby") and source(18256,"Maria Lumere"))
assert(not source(item,"Kor'geld"))
assert(not W.vendorPrice(814),"a dropped Flask of Oil has no verified fixed vendor price")
assert(W.findSources(nil,814)[1].kind=="Mob")
function UnitFactionGroup() return "Horde" end
assert(source(plans,hasana).map==1420 and not source(plans,lightspark) and source(plans,miranda))
W.db.vendorOffers[plans]={[11536]={removed=true}}
assert(not source(plans,miranda) and source(plans,hasana),"respect missing stock for one vendor")
W.db.vendorOffers[plans][10856]={removed=true}
local missing=W.findSources(nil,plans)[1]
assert(not missing.points and not missing.detail:find("Auction House"),"no auction fallback for a bound plan")
W.db.vendorOffers[plans]=nil
local supply=assert(source(item,"Kor'geld"))
assert(supply.map==1454 and supply.points[1]==.5615 and supply.points[2]==.3453 and supply.reported)
assert(not source(item,"Edna Mullby"))
assert(source(3371,"Flakk") and not source(item,"Flakk"))
for _,id in ipairs({3371,3372,8925,18256}) do assert(source(id,"Kor'geld")) end
mapID=1456
assert(W.findSources(nil,item)[1].map==1456)
local g=W.createFieldGuide(UIParent)
g:draw()
g.vendors:click()
assert(g.vendorMode and g.category:GetText()=="All supplies")
g.search:SetText("Kor'geld")
assert(#g.items.data==4)
g.search:SetText("Crystal Vial")
assert(g.selected==item and g.zones.data[1].map==1456)
g.zones.rows[1].waypoint:click()
assert(lastPin.map==1456)
g.search:SetText("")
g.category.options.Vials()
assert(#g.items.data==4)
g.vendors:click()
assert(not g.vendorMode and g.category:GetText()=="All materials")
g:Hide()
SlashCmdList.CRAFTINGWORKSHOP("vendor crystal vial")
assert(W.frame.selectedTab==3 and materialButton(item) and find("Kor'geld","label"))
-- One vendor failing to restock a material does not suppress other sellers.
W.db.vendorOffers[item]={[3348]={removed=true},[5555]={npc=5555,zone="Test zone",name="A visited merchant",
    map=1424,x=.7,y=.4,price=480,limited=false,seen=clock}}
local list=W.findSources(nil,item)
assert(not findSeller(list,"Kor'geld") and list[1].seller=="A visited merchant" and list[1].observed)
assert(findSeller(list,"Mani Winterhoof"))
-- Indoor visits and older records can have no usable coordinates.
W.db.vendorOffers[item][5555].x=nil
W.vendorRevision=1
g:Show()
g.vendors:click()
g.search:SetText("Crystal Vial")
assert(g.zones.data[1].observed and not g.zones.rows[1].waypoint:IsVisible())
g.category.options.Visited()
assert(#g.zones.data==1 and g.zones.data[1].seller=="A visited merchant")
g.category.options["Current zone"]()
assert(#g.zones.data>0)
for _,area in ipairs(g.zones.data) do assert(area.map==mapID) end
g.category.options["All supplies"]()
W.db.vendorOffers[item]={}
for npc in pairs(W.supplyIndex[item]) do W.db.vendorOffers[item][npc]={removed=true} end
W.vendorRevision=2
g:draw()
assert(g.selected==item and #g.zones.data==0 and g.track:IsVisible(),"keep supplies with no known sellers searchable")
local scroll=W.byID[17574].scroll
W.db.shops[scroll]={name="Old merchant",price=1400}
assert(W.source(W.byID[17574]):find("Old merchant in Unknown area"))
W.vendorRevision=3
g.search:SetText("Old merchant")
assert(g.selected==scroll and #g.zones.data==1)
g.track:click()
assert(W.db.tracker.gathering[scroll] and W.trackerFrame.items[1].item==scroll)
W.db.shops[scroll]=nil
W.db.vendorOffers[scroll]={[5555]={removed=true}}
W.vendorRevision=4
g.search:SetText(W.itemName(scroll))
assert(g.selected==scroll and #g.zones.data==0)
g.track:click()
assert(not W.db.tracker.gathering[scroll])
g.track:click()
assert(W.db.tracker.gathering[scroll],"an observed item can be tracked again after its last seller retires")
W.vendorRevision=5
g:draw()
assert(g.selected==scroll)
local total,items,places=0,{},0
for npc,v in pairs(W.supplyVendors) do
    assert(v.x>0 and v.x<1 and v.y>0 and v.y<1 and W.zoneNames[v.map])
    assert(v.faction=="A" or v.faction=="H" or v.faction=="N")
    places=places+1
    for id in pairs(v.items) do
        assert(W.names[id] and W.vendors[id] and W.supplyIndex[id][npc]==v)
        items[id]=true
        total=total+1
    end
end
local count=0
for _ in pairs(items) do count=count+1 end
assert(total==1182 and count==54 and places==159)
print("Verified "..total.." supply offers for "..count.." materials from "..places.." vendors, factions, search and pins.")
