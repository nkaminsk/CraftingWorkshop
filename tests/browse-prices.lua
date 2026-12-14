-- A completed browse prices the plan without inventing listings or sellers.
local W=dofile("tests/client.lua")
local checks=0
local function eq(got,want,why)
    assert(got==want,why.." (got "..tostring(got)..", wanted "..tostring(want)..")")
    checks=checks+1
end
local function has(text,part)
    assert(text:find(part,1,true),part.." missing from "..text)
    checks=checks+1
end
local function findItem(items,id)
    for _,item in ipairs(items) do
        if item.item==id then return item end
    end
    error("Missing item "..id)
end

local fish,vial,oil=6359,3371,W.byID[7837]
local herb=13463
Auctionator={API={v1={GetAuctionPriceByItemID=function() return 400 end}}}
W.saveSnapshot({[fish]=10,[herb]=100},{[fish]={}},2,{[fish]=8},true)
W.saveCheck(oil.item,{25,1})
eq(W.cost(fish).origin,"Your listings","old seller known")
eq(W.evaluate(oil).profit,nil,"old estimate has no buyable fish")
advance(10)
W.saveBrowseSnapshot({[fish]=100,[oil.item]=800,[vial]=9},3)
eq(W.market.stamp,W.now(),"complete browse timestamp")
eq(W.market.itemCount,3,"priced catalog items")
eq(W.market.browse,true,"summary mode saved")
eq(W.market.shared,nil,"old shared origin cleared")
eq(next(W.market.books),nil,"no price levels")
eq(next(W.market.owned),nil,"seller unknown")
eq(next(W.market.checked),nil,"old checks cleared")
eq(next(W.quotes),nil,"quotes cleared")
eq(W.price(herb),nil,"complete scan beats a stale or external price")
has(W.priceStatus(),"Browse")
has(W.priceStatus(true),"Browse")
local amount,label=W.lastScanAsk(oil.item)
eq(amount,800,"gathering shows updated ask")
has(label,"Browse")
local result=W.evaluate(oil)
eq(result.sell,800,"estimated unit ask")
eq(result.source,W.browseSource,"output source")
has(W.quoteLabel(oil.item,result.source),"Browse estimate")
eq(result.inputs[fish].origin,W.browseSource,"input source")
eq(result.inputs[fish].estimated,true,"input estimate flagged")
eq(result.inputs[fish].covered,nil,"unknown available quantity")
eq(result.inputs[fish].first,nil,"no implied first price level")
eq(result.inputs[vial].origin,"Vendor","cheaper vendor still wins")
eq(result.inputs[vial].estimated,nil,"vendor quote remains exact")
eq(result.cost,102,"two fish and one vendor vial for two oil")
eq(result.profit,658,"deduct auction cut from estimated profit")

-- Inventory only reduces the shopping goal. No price-level quantity
-- or owner from the preceding read may limit the replacement estimate.
W.init()
eq(W.cost(fish).origin,W.browseSource,"browse survives reload")
bags[fish]=3
local _,shop,_,values,targets=W.plan(true,{[oil.id]=5})
local row=findItem(shop,fish)
eq(row.count,7,"remaining fish after inventory")
eq(row.route.total,700,"unit estimate for remaining quantity")
eq(row.route.estimated,true,"shopping quote flagged")
eq(row.route.covered,nil,"no confirmed supply")
eq(row.atLow,nil,"no implied cheap stack")
eq(findItem(targets,fish).goal,10,"tracker still wants the full amount")
eq(values[oil.id].cost,102,"bags do not change replacement price")
eq(values[oil.id].inputs[fish].total,1000,"price all ten fish")
eq(W.forAmount(fish,9999).total,999900,"large order has no fictional depth")

W.db.plan={[oil.id]=5}
SlashCmdList.CRAFTINGWORKSHOP("plan")
local material=materialButton(fish)
eq(material.source:GetText(),W.browseSource,"compact shopping source")
local lines,oldLine={},GameTooltip.AddLine
GameTooltip.AddLine=function(_,line) lines[#lines+1]=line end
material.iconButton.scripts.OnEnter(material.iconButton)
GameTooltip.AddLine=oldLine
has(table.concat(lines," "),"Browse estimate")
W.frame:Hide()

-- Expired browse estimates remain visible as history in Gathering only.
advance(86400)
eq(W.price(fish),400,"fallback after expiry")
eq(W.cost(fish).origin,"Auctionator","expired source replaced")
amount,label=W.lastScanAsk(fish)
eq(amount,100,"last scan is not the fallback")
has(label,"over 24h")
W.db.neutral=true
W.useMarket()
eq(W.price(fish),nil,"other market has no faction estimates")
W.saveBrowseSnapshot({[fish]=60,[oil.item]=800},2)
eq(W.evaluate(oil).profit,618,"neutral cut on new estimates")
W.db.neutral=false
W.useMarket()
eq(W.lastScanAsk(fish),100,"neutral read preserved faction history")

local linen,bolt,robe=2589,2996,W.byID[7623]
W.db.known[2963]=true
W.saveBrowseSnapshot({[linen]=10,[bolt]=80,[robe.item]=500},3)
result=W.evaluate(robe)
eq(result.cost,70,"craft three cheaper intermediate bolts")
eq(result.inputs[bolt].origin,"Craft","keep intermediate route visible")
eq(result.inputs[bolt].estimated,true,"nested estimate flagged")

W.saveSnapshot({[fish]=40,[oil.item]=300},{[fish]={40,1}},2)
eq(W.market.browse,nil,"normal scan clears estimate mode")
eq(W.price(fish),40,"replacement price")
eq(W.evaluate(oil).profit,nil,"insufficient depth suppresses margin again")
eq(W.evaluate(oil).inputs[fish].covered,1,"one confirmed unit")
eq(W.evaluate(oil).source,"AH scan","display the source of the completed scan")
has(W.priceStatus(),"Full scan")
print("Passed "..checks.." browse estimate and market replacement assertions.")
