-- A recipe that vanished after a day must keep the last scan's prices.
local W=dofile("tests/client.lua")
local fish,oil,vial=6359,6371,3371
local recipe=W.byID[7837]
local day=86400
local function amber(text) return text:find("|cffffbf66",1,true) end
W.db.known[recipe.id]=true
W.db.plan={[recipe.id]=2}
W.db.filter="Buy missing"
bags[fish],bags[vial]=1,1
W.saveBrowseSnapshot({[fish]=120,[oil]=500,[13463]=150},3)
advance(3600)
W.saveBrowseSnapshot({[fish]=100,[oil]=800},2)
local stamp=clock
advance(day-1)
W.show()
assert(W.price(fish)==100 and not amber(W.frame.cached.text))
advance(1)
W.frame.scripts.OnUpdate(W.frame,.5)
assert(W.price(fish)==100,"one day is a warning, not an expiry")
assert(amber(W.frame.cached.text) and W.frame.cached.text:find("24h",1,true))
advance(5*3600)
W.init()
W.refresh()
assert(W.priceStatus(true):find("29h",1,true) and W.quoteTime(fish)==stamp)
assert(W.itemHistory(fish).count==2 and W.itemHistory(fish).median==110)
assert(not W.price(13463),"do not backfill an item absent from the last scan")
local offers=W.list("fire oil","cash",false)
assert(#offers==1 and offers[1].offer.spend==100 and offers[1].offer.cash==1420)
local _,_,_,estimates=W.plan(true)
local batch=estimates[recipe.id]
assert(batch.totalSell==3200 and batch.materialCost==408 and batch.totalProfit==2632)
assert(amber(W.quoteLabel(oil,batch.source)) and amber(W.frame.cached.text))

-- Current page prices and older estimates can coexist without changing
-- the old timestamp or crossing the two markets.
W.saveBrowsePage("Alliance",{[fish]=70})
assert(W.price(fish)==70 and W.price(oil)==800 and W.priceStatus():find("Partial"))
assert(not amber(W.quoteLabel(fish,W.browseSource)) and amber(W.priceStatus(true)))
assert(W.evaluate(recipe).totalProfit==1376)
W.db.neutral=true
W.useMarket()
assert(not W.price(fish) and not W.price(oil) and not amber(W.priceStatus()))
W.db.neutral=false
W.useMarket()
advance(stamp+14*day-clock-1)
assert(W.price(oil)==800 and W.price(fish)==70)
advance(1)
assert(not W.price(oil) and W.price(fish)==70 and not W.evaluate(recipe).totalProfit)
assert(not W.itemHistory(oil) and #W.list("fire oil","cash",false)==0)
advance(29*3600)
assert(not W.price(fish) and not W.priceStatus():find("Partial"),"partial prices age from their own page")
W.saveBrowseSnapshot({[oil]=901},1)
assert(W.price(oil)==901 and not amber(W.priceStatus()) and not W.price(fish))
print("Verified saved scan rankings, batch totals, age labels, mixed pages, markets and 14-day cutoff.")
