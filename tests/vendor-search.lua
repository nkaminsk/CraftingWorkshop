-- Searching and sorting the guide must not leak an unrelated seller's
-- discount into a city, vendor or character-specific result.
local W=dofile("tests/client.lua")
local vial,merchant=8925,1286
local npc,name,price=990001,"Discount supplier",400
function UnitGUID() return "Creature-0-123-42-555-"..npc.."-000000AB" end
function UnitName() return name end
function GetZoneText() return W.zoneNames[mapID] end
function GetMerchantItemID() return vial end
function C_MerchantFrame.GetItemInfo()
    return {price=price*5,stackCount=5,numAvailable=-1,isPurchasable=true}
end
W.scanVendor()
mapID=1453
local g=W.createFieldGuide(UIParent)
g:selectMethod("Vendors","Edna Mullby")
local row=materialButton(vial)
row:click()
assert(g.value.text=="Base  500c" and row.detail.text:find("Base price") and row.price.text=="500c",
    "reports use the reference price before a visit")
g.sort.options["Highest price"]()
assert(materialButton(vial).entry.ask==500,"sort by filtered price")
npc,name,price=merchant,"Edna Mullby",480
C_Map.GetPlayerMapPosition=function() return nil end
W.scanVendor()
g:draw()
row=materialButton(vial)
row:click()
assert(row.entry.ask==480 and row.price.text=="480c" and g.value.text=="Vendor  480c")
assert(row.detail.text:find("Visited") and W.vendorPrice(vial)==400,"planner keeps cheapest seller")
local here=g.zones.data[1]
assert(here.observed and here.points and here.points[1]==W.supplyIndex[vial][merchant].x,
    "same seller and map can fall back to the reported position")
assert(not W.db.shops[vial].removed and not W.vendorOffers(vial)[merchant].x,"keep observed data separate")
g.search:SetText("Crystal Vial")
assert(g.value.text=="Vendor  400c")
g.category.options["Current zone"]()
assert(g.value.text=="Vendor  480c")
-- The same merchant now offers a vial outside her reported stock.
local extra=18256
function GetMerchantItemID() return extra end
W.scanVendor()
local new=W.vendorSources(extra)[1]
assert(new.seller==name and new.observed and new.reportedPin and new.points[1]==here.points[1])
function GetMerchantItemID() return vial end
mapID=1448
W.scanVendor()
g.category.options.Visited()
g.search:SetText("Edna Mullby")
assert(not g.zones.data[1].points,"do not send a visitor to the previous map")
print("Verified seller and zone pricing, filtered sorting and same-map merchant pins.")
