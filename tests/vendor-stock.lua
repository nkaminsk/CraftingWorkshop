-- Live prices, recipe scrolls and observed sellers must stay per-character.
local vial,scroll,herb=8925,13494,13463
local first,second,third=990001,990002,990003
CraftingWorkshopDB={shops={[vial]={name="Apothecary",zone="Azshara",price=380,limited=false}}}
local W=dofile("tests/client.lua")
local npc,vendor,zone,filter=first,"Apothecary","Azshara",0
local rows
local function stock(id,price,count,available)
    return {id=id,price=price,stackCount=count or 1,numAvailable=available or -1,isPurchasable=true}
end
function UnitGUID(unit)
    assert(unit=="npc")
    if npc then return "Creature-0-123-42-555-"..npc.."-000000AB" end
end
function UnitName(unit) return unit=="npc" and vendor or "Tester" end
function GetZoneText() return zone end
function GetBuildInfo() return "1.60.1","71346" end
LE_LOOT_FILTER_ALL=0
function GetMerchantFilter() return filter end
function GetMerchantNumItems() return #rows end
function GetMerchantItemID(i) return rows[i].id end
function C_MerchantFrame.GetItemInfo(i) if not rows[i].pending then return rows[i] end end
local function visit(...)
    rows={...}
    W.scanVendor()
end

assert(W.vendorPrice(vial)==380,"keep the one-merchant price on upgrade")
visit(stock(vial,1500,5),stock(scroll,15000,1,1))
assert(W.db.shops[vial].npc==first and W.vendorPrice(vial)==300,"identify the seller and calculate the unit price")
local seen=W.vendorOffers(vial)[first]
assert(seen.x==.2 and seen.y==.3 and seen.map==1447 and seen.zone=="Azshara")
assert(seen.seen==clock and seen.build=="71346")
assert(W.vendorOffers(scroll)[first].available==1 and W.vendorPrice(scroll)==nil)
assert(W.cost(vial).price==300)

-- Another NPC can even have the same display name. Keep the best per
-- item and never replace unlimited stock with a cheaper limited offer.
npc=second
visit(stock(vial,250),stock(scroll,12000,1,1))
assert(W.vendorOffers(vial)[first].price==300 and W.vendorOffers(vial)[second].price==250)
assert(W.cost(vial).price==250 and W.db.shops[scroll].npc==second)
visit(stock(vial,180,1,2),stock(scroll,12000,1,0))
assert(W.cost(vial).price==300 and W.db.shops[scroll].npc==first)
assert(W.vendorOffers(vial)[second].available==2 and W.vendorOffers(scroll)[second].restriction)
visit(stock(vial,200),stock(vial,100,1,1),stock(scroll,12000,1,1))
assert(W.cost(vial).price==200,"a duplicate restricted slot cannot mask the regular offer")

-- No destructive conclusions from filters, buyback, missing IDs, loading
-- slots, empty reads, mismatched NPCs or the game refusing a read.
filter=3
visit(stock(herb,100))
filter=0
MerchantFrame.selectedTab=2
visit(stock(herb,100))
MerchantFrame.selectedTab=1
visit(stock(herb,100),stock(nil,100))
visit(stock(herb,100),{id=scroll,pending=true})
visit(stock(herb,100),stock(scroll,100,0))
visit()
local count=GetMerchantNumItems
local calls=0
function GetMerchantNumItems() calls=calls+1 return calls end
visit(stock(herb,100))
GetMerchantNumItems=count
function issecretvalue() return true end
visit(stock(herb,100))
issecretvalue=nil
local get=C_MerchantFrame.GetItemInfo
C_MerchantFrame.GetItemInfo=function() error("merchant closed") end
visit(stock(herb,100))
C_MerchantFrame.GetItemInfo=function(i) npc=third return get(i) end
visit(stock(herb,100))
C_MerchantFrame.GetItemInfo=get
npc=second
assert(W.cost(vial).price==200 and W.db.shops[scroll].npc==second)
visit(stock(herb,100))
assert(W.vendorOffers(vial)[second].removed and W.vendorOffers(scroll)[second].removed)
assert(W.db.shops[vial].npc==first and W.cost(vial).price==300,"reselect the surviving seller")
assert(W.db.shops[scroll].npc==first and W.vendorOffers(scroll)[first].price==15000)

-- Trustworthy reads can also retire a catalog-only suggestion. With no
-- live sellers left, do not resurrect an old name-only location.
W.supplyVendors={[third]={items={[vial]=true,[scroll]=true}}}
npc=third
filter=2
visit(stock(herb,120))
assert(not W.vendorOffers(vial)[third])
filter=0
visit(stock(herb,120))
assert(W.vendorOffers(vial)[third].removed and W.vendorOffers(scroll)[third].removed)
npc=first
visit(stock(herb,130))
assert(not W.db.shops[vial] and not W.db.shops[scroll])
assert(not W.source(W.byID[17574]):find("Apothecary"))
assert(W.vendorPrice(vial)==W.vendors[vial])
npc=second
mapID,zone=1448,"Felwood"
visit(stock(vial,175),stock(scroll,12500))
assert(W.db.shops[vial].zone==zone and W.db.shops[vial].map==1448 and W.cost(vial).price==175)
assert(W.db.shops[scroll].npc==second and W.vendorPrice(scroll)==12500)
-- A temporary position failure in the same zone must not erase the last
-- good coordinates, or carry those coordinates over to a different map.
C_Map.GetPlayerMapPosition=function() return {GetXY=function() return 0,0 end} end
advance(1)
W.scanVendor()
assert(W.db.shops[vial].x==.2 and W.db.shops[vial].seen==clock)
mapID=1447
W.scanVendor()
assert(not W.db.shops[vial].x and W.db.shops[vial].map==1447)
local saved=CraftingWorkshopDB
CraftingWorkshopDB={}
W.init()
assert(not W.db.shops[vial] and not W.vendorOffers(vial))
CraftingWorkshopDB=saved
W.init()
assert(W.vendorPrice(vial)==175 and W.vendorOffers(vial)[third].removed)
print("Passed multiple sellers, limited scrolls, migration, filtered and partial stock, and seller retirement.")
