-- A page updates only the items we actually saw, including on interruption.
local W=dofile("tests/client.lua")
local api=C_AuctionHouse
local oil,fish,vial=6371,6359,3371
local recipe=assert(W.byID[7837])
assert(recipe.item==oil)
local rows,complete,reads,log={},false,0,""
W.note=function(text) log=text end
function api.SendBrowseQuery() rows,complete={},false end
function api.HasFullBrowseResults() return complete end
function api.GetBrowseResults() reads=reads+1 return rows end
function api.RequestMoreBrowseResults() end
local function ask(id,price)
    return {itemKey={itemID=id},minPrice=price,totalQuantity=20}
end
local function page(list,last,missingPayload)
    local first=#rows==0
    for _,row in ipairs(list) do rows[#rows+1]=row end
    complete=last==true
    if first then send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    elseif missingPayload then send("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
    else send("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",list) end
    advance(1)
end
W.saveSnapshot({[fish]=10,[oil]=800,[vial]=4},{[fish]={},[oil]={800,4},[vial]={4,1}},3,{[fish]=1},true)
local previous=W.market.stamp
assert(not W.evaluate(recipe).profit,"old scan only saw our own fish")
W.db.plan={[7837]=2}
W.db.studied.Alchemy,W.db.known[7837]=true,true
advance(80000)
W.show(nil,nil,2)
local planRow=find("Fire Oil","label").parent
local render=W.frame:GetScript("OnUpdate")
send("AUCTION_HOUSE_SHOW")
W.scan()
local firstTime=W.now()
page({ask(fish,120),ask(fish,110)})
assert(W.busy() and W.price(fish)==110,"publish the new page even when the previous scan was cheaper")
assert(W.quoteTime(fish)==firstTime and W.quoteTime(oil)==previous,"do not refresh unrelated items")
assert(W.cost(fish).origin==W.browseSource and W.evaluate(recipe).materialCost==224,"replace old ownership and supply")
local _,_,_,estimates=W.plan(true)
assert(estimates[7837].materialCost==448 and estimates[7837].totalProfit==2592)
render(W.frame,.5)
assert(planRow.state:GetText()=="Profit  "..W.ui.priceColor(2592),"visible plan includes the first page")
assert(W.priceStatus():find("Partial") and W.market.stamp==previous)
page({ask(fish,105),ask(oil,900)})
assert(W.price(fish)==105 and W.lastScanAsk(oil)==900 and reads==1,"consume the page payload only")
render(W.frame,.5)
assert(planRow.ask:GetText()=="Sale  3600c" and planRow.state:GetText()=="Profit  "..W.ui.priceColor(2992))
W.frame:Hide()
local secondTime=W.quoteTime(fish)
page({ask(fish,150)},false,true)
assert(W.price(fish)==105 and reads==2,"cumulative fallback never raises a same-scan minimum")
page({ask(fish,1),ask(vial,-3)})
assert(not W.busy() and W.price(fish)==105 and W.price(vial)==4,"discard the whole malformed page")
assert(not log:find("unchanged") and log:find("kept"),"explain partial results on interruption")
W.init()
assert(W.price(fish)==105 and W.quoteTime(fish)==secondTime and W.lastScanAsk(oil)==900)
advance(6500)
assert(W.price(vial)==4 and W.price(fish)==105,"a new page leaves older prices usable")
W.scan()
page({ask(fish,250)})
send("AUCTION_HOUSE_CLOSED")
assert(W.price(fish)==250 and W.price(oil)==900,"closing the window retains each known price")
assert(W.itemHistory(fish).count==1 and W.itemHistory(fish).median==10,"partial pages never enter history")
advance(86401)
assert(W.price(fish)==250 and W.price(oil)==900,"an interrupted page stays available after a day")
assert(W.priceStatus():find("Partial"),"do not present a partial scan as complete")
assert(select(2,W.lastScanAsk(nil)):find("over 24h"),"label old partial prices in Used in recipes")
send("AUCTION_HOUSE_SHOW")
W.scan()
page({ask(fish,1)})
rows[1]=ask(fish,300)
page({ask(vial,4)},true)
assert(W.price(fish)==300 and not W.price(oil),"the complete buffer is authoritative")
assert(W.market.stamp>previous and not W.priceStatus():find("Partial"))
-- With a large cumulative result the last page can arrive several
-- frames before final pricing finishes. It still belongs to this scan.
advance(2)
W.scan()
local first,final={},{}
for i=1,500 do first[i]=ask(fish,450) final[i]=ask(oil,440) end
page(first)
for _,row in ipairs(final) do rows[#rows+1]=row end
complete=true
send("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",final)
assert(W.busy(),"the cumulative list spans two pricing frames")
send("AUCTION_HOUSE_CLOSED")
advance(1)
assert(W.price(oil)==440 and W.price(fish)==450,"keep the last received page on close during pricing")
assert(W.itemHistory(fish).count==2 and W.itemHistory(fish).points[2].price==300)
-- A browse scan can share the client with Auctionator. Each new page
-- should not ask it for every other reagent again.
local fallbackReads=0
Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id)
    if id==13463 then fallbackReads=fallbackReads+1 return 950 end
end}}}
send("ADDON_LOADED","Auctionator")
advance(86401)
assert(W.price(13463)==950)
send("AUCTION_HOUSE_SHOW")
W.scan()
page({ask(fish,90)})
assert(W.price(13463)==950 and W.price(fish)==90)
page({ask(oil,305)})
assert(W.price(13463)==950 and fallbackReads==1,"avoid repeatedly querying an unchanged fallback")
page({ask(13463,875)})
assert(W.price(13463)==875,"an incoming page supersedes the cached fallback")
send("AUCTION_HOUSE_CLOSED")
-- With All professions open, one price change should reach nested
-- ingredients without repricing unrelated recipes or looping on transmutes.
W.db.known[2963]=true
for id=17559,17566 do W.db.known[id]=true end
W.saveBrowseSnapshot({[2589]=10,[2996]=80,[fish]=30,[oil]=250},4)
local robe=W.byID[7623]
assert(W.evaluate(robe).materialCost==70 and W.evaluate(recipe).materialCost==64)
local cachedPrice,oilReads=W.cachedPrice,0
function W.cachedPrice(id)
    if id==fish or id==oil then oilReads=oilReads+1 end
    return cachedPrice(id)
end
send("AUCTION_HOUSE_SHOW")
W.scan()
page({ask(2589,20),ask(7076,150)})
assert(W.evaluate(robe).materialCost==130,"linen price flows through bolts into the robe")
assert(W.evaluate(recipe).materialCost==64 and oilReads==0,"skip reevaluating unrelated recipes")
send("AUCTION_HOUSE_CLOSED")
print("Verified incremental prices, plan totals, interruptions, reload, expiry and full scan replacement.")
