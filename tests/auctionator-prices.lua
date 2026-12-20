-- A valid provider can supersede a day-old quote without replacing history.
-- A separate auction addon may still be installed, with prices of its
-- own. Its saved buyouts must not become Workshop prices.
local unrelatedReads=0
TSM_API={GetCustomPriceValue=function() unrelatedReads=unrelatedReads+1 return 1 end}
local W=dofile("tests/client.lua")
local recipe=W.byID[19047]
local output,salt,hide=15407,15409,8171
local prices={[output]=122222,[salt]=219598,[hide]=500}
local calls={}
local function price(caller,id)
    assert(caller=="CraftingWorkshop" and type(id)=="number")
    calls[id]=(calls[id] or 0)+1
    return prices[id]
end
assert(not W.price(output) and not W.evaluate(recipe).totalProfit)
assert(unrelatedReads==0)
Auctionator={API={v1={GetAuctionPriceByItemID=price}}}
send("ADDON_LOADED","Auctionator")
local v=W.evaluate(recipe)
assert(v.source=="Auctionator" and v.sell==122222)
assert(v.totalSell==244444 and v.materialCost==220098 and v.totalProfit==12124)
assert(W.priceStatus():find("Auctionator fallback",1,true))
assert(not W.market.stamp and not next(W.market.prices))
assert(not W.lastScanAsk(output) and not W.lastScanAsk(nil))
local _,_,_,estimates=W.plan(true,{[recipe.id]=3})
assert(estimates[recipe.id].units==6 and estimates[recipe.id].totalProfit==36372)
assert(calls[output]==1 and calls[salt]==1 and calls[hide]==1,"reuse quotes for a batch")

calls={}
W.saveSnapshot({[output]=125000,[hide]=400},{[hide]={400,1}},2)
assert(W.price(output)==125000 and not W.price(salt))
assert(not W.forAmount(hide,2).total and not next(calls))
advance(86401)
assert(W.price(output)==122222 and W.lastScanAsk(output)==125000)
assert(not W.quoteLabel(output,"Auctionator"):find("old"),"provider prices do not inherit scan age")
assert(W.evaluate(recipe).totalProfit==12124)
for _,invalid in ipairs({false,0,-3,math.huge,0/0,1e15,"9g"}) do
    prices[output]=invalid
    W.invalidate()
    calls={}
    assert(W.price(output)==125000 and W.evaluate(recipe).totalProfit==17402,
        "a broken provider should leave the saved estimate available")
    assert(calls[output]==1,"cache misses too")
end
Auctionator=nil
W.invalidate()
assert(W.price(output)==125000 and not W.evaluate(recipe).totalProfit,"missing salt remains unknown")
advance(13*86400)
assert(not W.price(output) and not W.evaluate(recipe).totalProfit)
assert(W.lastScanAsk(output)==125000,"expired asks stay available as history only")
assert(unrelatedReads==0)
print("Passed optional price fallback, totals, scan history, caching and malformed auction prices.")
