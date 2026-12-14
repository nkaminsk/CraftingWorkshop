-- Quantity pricing, delayed profession data, full scan stress and UI integration.
local W=dofile("tests/client.lua")
local n=0
local function eq(a,b,key)
    if a~=b then error(key.." received "..tostring(a).." expected "..tostring(b)) end
    n=n+1
end
local function checkBook(id,cells)
    W.saveCheck(id,cells)
end
local potion,oil=W.byID[17574],W.byID[7837]
local ready=false
C_TradeSkillUI.IsTradeSkillReady=function() return ready end
send("TRADE_SKILL_SHOW")
advance(.3)
eq(W.status(potion),"Unchecked","loading query ignored")
ready=true
advance(.6)
eq(W.status(potion),"Learned","retried profession")
send("TRADE_SKILL_CLOSE")
send("AUCTION_HOUSE_SHOW")
eq(#AuctionHouseFrame.children,1,"single native control")
eq(find("Workshop Scan","Button").parent,AuctionHouseFrame,"native scan without plugin")
SlashCmdList.CRAFTINGWORKSHOP("")
eq(W.frame.selectedTab,1,"workshop starts in opportunities")

-- Undo one unusually low ask when a craft needs two fish.
checkBook(6359,{100,1,900,5})
checkBook(6371,{800,5})
local priced=W.evaluate(oil)
eq(priced.inputs[6359].price,500,"average of two levels")
eq(priced.cost,502,"cost for one oil")
eq(priced.profit,258,"per-item profit after cut")
eq(priced.inputs[6359].first,1,"one unit at lowest")
checkBook(6359,{100,1})
eq(W.evaluate(oil).profit,nil,"hide unsupported estimate")
eq(W.evaluate(oil).inputs[6359].covered,1,"covered units")
checkBook(6359,{200,5})
eq(W.evaluate(oil).cost,202,"new item check reprices oil")
local vial=3371
checkBook(vial,{2,2,10,6})
local blended=W.forAmount(vial,5)
eq(blended.total,16,"switch to vendor above vendor price")
eq(blended.vendorUnits,3,"vendor units")
eq(blended.price,3.2,"weighted unit average")
W.db.plan={[7837]=5}
checkBook(6359,{100,2,200,2,300,2,400,2})
local _,shopping=W.plan()
local lookup={}
for _,entry in ipairs(shopping) do lookup[entry.item]=entry end
eq(lookup[6359].route.origin,"Check supply","shopping shortage")
eq(lookup[6359].route.covered,8,"known supply")
eq(lookup[vial].route.vendorUnits,3,"vendor quantity in plan")
bags[6359]=3
_,shopping=W.plan()
for _,entry in ipairs(shopping) do
    if entry.item==6359 then eq(entry.route.total,1600,"shopping price after bag adjustment") end
end

-- Verify the tooltip handlers are available on a missing-price recipe.
SlashCmdList.CRAFTINGWORKSHOP("Fire Oil")
local icon=find("Fire Oil","label").parent.iconButton
icon.scripts.OnEnter(icon)
local vialRow=find("Empty Vial","label")
local vialIcon=vialRow.parent.iconButton
vialIcon.scripts.OnEnter(vialIcon)
IsShiftKeyDown=function() return true end
vialRow.parent:click()
eq(W.frame:IsShown(),true,"shift-click stays in Workshop")
eq(find("Merchant","label"):IsVisible(),true,"vial sources selected")
eq(find("Set waypoint","Button").parent.entry.item,3371,"empty vial seller location")
IsShiftKeyDown=function() return false end

-- A price that wins for one unit can lose on the rest of a recipe.
W.db.known[2963]=true
checkBook(2996,{10,1,120,9})
checkBook(2589,{11,10})
W.db.plan={[7623]=1}
local robe=W.evaluate(W.byID[7623])
eq(robe.cost,64,"one bought bolt, two crafted bolts and thread")
eq(robe.inputs[2996].craftUnits,2,"make remaining bolts")
local _,basket,intermediates=W.plan()
local want={}
for _,entry in ipairs(basket) do want[entry.item]=entry.count end
eq(want[2996],1,"only the cheapest bolt")
eq(want[2589],4,"cloth for two bolts")
eq(intermediates[1].times,2,"intermediate quantity")
checkBook(2589,{11,2,60,2})
eq(W.evaluate(W.byID[7623]).cost,162,"reserve cheap cloth only once across the intermediate batches")
_,basket=W.plan()
local checkout=0
for _,entry in ipairs(basket) do checkout=checkout+entry.route.price*entry.count end
eq(checkout,W.evaluate(W.byID[7623]).cost,"same replacement cost and shopping estimate")
checkBook(2589,{11,2})
eq(W.evaluate(W.byID[7623]).cost,162,"buy remaining bolt when cheap cloth runs out")
eq(W.evaluate(W.byID[7623]).inputs[2996].craftUnits,1,"make one bolt and buy two")
checkBook(2996,{10,1})
eq(W.evaluate(W.byID[7623]).cost,nil,"incomplete intermediate supply suppresses estimate")
eq(W.evaluate(W.byID[7623]).inputs[2996].shortage,true,"nested shortage flag")
checkBook(2996,{10,1,120,9})
checkBook(2589,{11,10})
W.db.plan={[3915]=1,[7623]=1}
_,basket,intermediates=W.plan()
for _,entry in ipairs(basket) do want[entry.item]=entry.count end
eq(want[2996],1,"share first listing between recipes")
eq(want[2589],6,"six cloth for three bolts")
eq(intermediates[1].times,3,"other recipe consumes first listing")
bags[2996]=2
_,basket,intermediates=W.plan()
eq(intermediates[1].times,1,"reduce missing before assigning listings")

-- Cross-check 100,000 synthetic auction rows against an independently sorted book.
local ids,oracle={},{}
for id in pairs(W.names) do ids[#ids+1]=id end
table.sort(ids)
math.randomseed(501)
for i=1,100000 do
    local id=ids[math.random(#ids)]
    local price,quantity=math.random(50,1000),math.random(1,200)
    if i%15==0 then price=0 end
    auctionRows[i]={id,quantity,price*quantity}
    if price>0 then
        local levels=oracle[id] or {}
        levels[price]=(levels[price] or 0)+quantity
        oracle[id]=levels
    end
end
W.scan()
send("REPLICATE_ITEM_LIST_UPDATE")
eq(W.busy(),true,"full scan chunked")
eq(W.market.stamp,nil,"no partial snapshot")
advance(.2)
eq(W.busy(),false,"full scan completed")
local count=0
for id,levels in pairs(oracle) do
    local prices={}
    for price in pairs(levels) do prices[#prices+1]=price end
    table.sort(prices)
    local actual=W.market.books[id]
    assert(actual and #actual==math.min(#prices,4)*2)
    for i=1,math.min(#prices,4) do
        assert(prices[i]==actual[2*i-1] and levels[prices[i]]==actual[i*2])
    end
    assert(prices[1]==W.price(id))
    count=count+1
end
eq(count,W.market.itemCount,"all item levels match")
eq(W.itemHistory(next(W.market.prices)).count,1,"one snapshot after a full scan")
W.db.job="All professions"
W.db.filter="All recipes"
for _,r in ipairs(W.recipes) do W.db.known[r.id]=true end
W.invalidate()
local rows=W.list("","profit",false)
eq(#rows,#W.recipes,"all professions after native scan")
for _,row in ipairs(rows) do
    local result=row.value
    if result.profit then
        local inputCost=0
        for _,mat in ipairs(row.recipe.mats) do
            local route=result.inputs[mat[1]]
            inputCost=inputCost+(route.total or mat[2]*route.price)
        end
        assert(math.abs(inputCost/result.yield-result.cost)<0.001)
        assert(math.abs(result.sell-result.fee-result.cost-result.profit)<0.001)
    end
end
print("Passed "..n.." assertions and verified 100,000 listings across "..count.." items.")
