-- A complete price table can supply one point on upgrade. Reconstructing
-- the same scan after partial page writes would misdate some prices.
local W=dofile("tests/client.lua")
local function oldScan()
    return {prices={[13463]=100,[13457]=300},stamp=clock-86400,itemCount=2,
        checked={},partial={},browse=true}
end
local faction,neutral=oldScan(),oldScan()
neutral.partial[13463]=clock-3600
W.db.markets={Alliance=faction,Blackwater=neutral}
W.init()
local h=W.itemHistory(13463)
assert(h and h.count==1 and h.points[1].stamp==clock-86400,"keep a clean existing full scan")
assert(h.points[1].when:find("local"),"do not assign today's realm time to yesterday's scan")
W.saveBrowseSnapshot({[13463]=90},1)
W.init()
assert(W.itemHistory(13463).count==2 and W.itemHistory(13463).median==95)
W.db.neutral=true
W.useMarket()
assert(W.price(13463)==100 and not W.itemHistory(13463))
local checked=oldScan()
checked.checked[13463]=clock
W.db.markets.Blackwater=checked
W.init()
assert(not W.itemHistory(13463))
local missing=oldScan()
missing.prices[13457]=nil
W.db.markets.Blackwater=missing
W.init()
assert(not W.itemHistory(13463))
local old=oldScan()
old.stamp=clock-15*86400
W.db.markets.Blackwater=old
W.init()
assert(not W.itemHistory(13463))
print("Verified clean upgrade from the last complete scan and rejection of mixed or aged quotes.")
