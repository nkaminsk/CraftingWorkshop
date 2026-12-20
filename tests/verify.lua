local W=dofile("tests/client.lua")
local n=0
local function eq(actual,expected,title)
    if actual~=expected then error(title..": "..tostring(actual).." vs "..tostring(expected)) end
    n=n+1
end
local function near(a,b,title) eq(math.abs(a-b)<0.0001,true,title) end
local api=SlashCmdList.CRAFTINGWORKSHOP
local fire, frost, oil = W.byID[17574], W.byID[17575], W.byID[7837]
eq(#W.recipes,1992,"recipes for one faction")
local catalog={}
for _, r in ipairs(W.recipes) do
    catalog[r.item]=true
    if r.scroll then catalog[r.scroll]=true end
    for _,mat in ipairs(r.mats) do catalog[mat[1]]=true end
    assert(W.names[r.item] and W.byID[r.id]==r and r.yield>0 and #r.mats>0 and #r.source>0,r.id)
    for _,m in ipairs(r.mats) do assert(W.names[m[1]] and m[2]>0) end
    if r.scroll then assert(W.names[r.scroll],"missing recipe scroll "..r.scroll) end
end
for _,pool in pairs(W.catalogExtras) do
    for _,recipe in ipairs(pool) do
        for _,mat in ipairs(recipe.mats) do
            assert(W.names[mat[1]] and W.byReagent[mat[1]])
            catalog[mat[1]]=true
        end
    end
end
for id, rows in pairs(W.spots) do
    catalog[id]=true
    assert(W.names[id])
    for _,spot in ipairs(rows) do
        assert(W.zoneNames[spot.map],spot.map)
        assert(#spot.points%2==0)
        for _,point in ipairs(spot.points) do assert(point>0 and point<1) end
    end
end
for id,name in pairs(W.names) do
    assert(catalog[id],"unused item included in auction scan: "..name)
end
api("")
eq(W.frame:IsShown(),true,"slash command opens window")
eq(W.status(fire),"Unchecked","start without fake knowledge")
eq(W.evaluate(fire).profit,nil,"unknown price")
send("TRADE_SKILL_SHOW")
advance(1)
eq(W.status(fire),"Learned","known recipe")
eq(W.status(frost),"Unlearned","unlearned")
eq(W.db.studied.Tailoring,nil,"other profession")
eq(W.source(frost):find("Winterspring")~=nil,true,"missing source")
send("AUCTION_HOUSE_SHOW")
auctionRows={{13457,2,75000},{13457,5,160000},{7068,3,48000},{13463,5,20000},{13463,4,0},{6359,2,4100},{6371,3,9000}}
for i=1,900 do table.insert(auctionRows,{460000,4,500}) end
find("Workshop Scan","Button"):click()
send("REPLICATE_ITEM_LIST_UPDATE")
eq(W.busy(),true,"multi-frame scan")
eq(W.market.prices[13457],nil,"no partial results")
advance(0.05)
eq(W.busy(),false,"scan finishes")
eq(W.price(13457),32000,"AH per item")
W.scan()
eq(W.busy(),false,"respect local cooldown")
eq(W.price(13463),4000,"bid-only excluded")
eq(W.cost(8925).price,500,"catalog base vial")
eq(W.evaluate(fire).cost,20500,"reagent cost")
eq(W.evaluate(fire).fee,1600,"fee")
eq(W.evaluate(fire).profit,9900,"unit profit")
local threshold=W.evaluate(fire).breakEven
eq(threshold-math.floor(threshold*0.05)>=20500,true,"break-even covers cost")
eq(threshold-1-math.floor((threshold-1)*0.05)<20500,true,"one copper lower loses gold")
eq(W.evaluate(oil).cost,(4100+W.vendors[3371])/2,"multiple outputs")
W.db.neutral=true
W.useMarket()
eq(W.cut,15,"neutral market")
eq(W.price(13457),nil,"market isolation")
W.db.neutral=false
W.useMarket()
eq(W.cut,5,"faction market")
api("Greater Fire Protection Potion")
eq(W.db.selected,17574,"recipe search")
local recipeIcon=find("Greater Fire Protection Potion","label").parent.iconButton
recipeIcon.scripts.OnEnter(recipeIcon)
near(W.evaluate(fire).roi,9900/20500*100,"ROI is profit divided by cost")
eq(W.evaluate(frost).roi,nil,"no ROI on unknown output")
find("Add to plan","Button"):click()
eq(W.db.plan[17574],1,"planned craft")
CraftingWorkshopFrameTab2:click()
find("+","Button"):click()
eq(W.db.plan[17574],2,"increase via GUI")
find("Remove","Button"):click()
eq(W.db.plan[17574],nil,"remove via GUI")
send("MERCHANT_SHOW")
advance(.2)
eq(W.cost(8925).price,400,"discounted pack divided")
eq(W.db.shops[8925].zone,"Azshara","vendor location")
api("Dreamfoil")
eq(#W.list("dreamfoil","profit",false)>2,true,"reagent search")
bags[13463]=15
bags[7068]=8
local routes=W.findSources(fire,13463)
local spot
for _,row in ipairs(routes) do if row.map==1447 then spot=row end end
eq(W.gatherSavings(13463,W.cost(13463)),4000,"value per gathered herb")
eq(routes[1].matches>0,true,"zones with other recipe materials first")
W.pin(spot)
eq(lastPin.map,1447,"pin")
local px=lastPin.x
W.pin(spot)
eq(px~=lastPin.x,true,"cycle pins")
W.db.plan={[17574]=10,[17575]=10}
local queue, shopping, sub=W.plan()
local byItem={}
for _,item in ipairs(shopping) do byItem[item.item]=item.count end
eq(byItem[13463],5,"reserve shared herb once")
eq(byItem[7068],2,"inventory matches")
eq(byItem[8925],20,"combined vials")
W.db.known[2963]=true
W.saveCheck(2589,{11,100})
W.saveCheck(2996,{900,100})
eq(W.cost(2996).price,22,"recursive cost")
W.db.plan={[7623]=1}
bags[2996]=1
bags[2589]=1
queue,shopping,sub=W.plan()
eq(sub[1].times,2,"intermediates")
eq(sub[1].recipe.id,2963,"intermediate spell")
for _,item in ipairs(shopping) do if item.item==2589 then eq(item.count,3,"cloth reserved") end end
for id=17559,17566 do W.db.known[id]=true end
W.invalidate()
eq(W.cost(7076).price,nil,"cannot create value from an unpriced cycle")
W.saveCheck(12803,{3000,100})
eq(W.cost(7076).price,3000,"earth from life")
eq(W.cost(7078).price,3000,"fire through transmute loop")
eq(W.cost(7082).price,3000,"air through transmute loop")
W.db.plan={[17560]=1}
queue,shopping,sub=W.plan()
eq(#shopping,1,"one input for Fire to Earth")
eq(shopping[1].item,7078,"require Fire rather than cycling through Earth")
eq(#sub,0,"no Earth to Water to Air to Fire to Earth loop")
-- A Cindercloth Cloak also needs Fire. Its chain can start at Life
-- because the resulting Fire makes a cloak, never another Earth.
W.db.known[18418]=true
bags[14048],bags[14341]=5,1
W.db.plan[18418]=1
queue,shopping,sub=W.plan()
eq(#shopping,2,"one Fire for Earth and one Life for the cloak")
eq(shopping[1].item,7078,"keep the transmute input")
eq(shopping[2].item,12803,"cloak transmute chain grounded at Life")
eq(#sub,4,"four intermediate transmutes for the cloak")
bags[14048],bags[14341]=nil,nil
W.db.job=W.jobs[1]
W.db.filter="All recipes"
for _,r in ipairs(W.recipes) do W.db.known[r.id]=true end
local prices,books=W.market.prices,W.market.books
local all,count={},0
for id in pairs(W.names) do all[id]=10000 count=count+1 end
W.saveSnapshot(all,{},count)
eq(#W.list("","profit",false),#W.recipes,"all recipes priced")
for _,r in ipairs(W.recipes) do
    assert(W.evaluate(r).profit)
    W.db.plan={[r.id]=2}
    W.plan()
end
W.db.plan={}
W.db.known={}
W.saveSnapshot(prices,books,6)
advance(901)
W.scan()
send("REPLICATE_ITEM_LIST_UPDATE")
send("AUCTION_HOUSE_CLOSED")
advance(1)
eq(W.busy(),false,"close mid-scan")
eq(W.price(13457),32000,"previous scan retained")
send("AUCTION_HOUSE_SHOW")
advance(901)
local scan=AuctionHouseFrame.children[1]
scan.scripts.OnUpdate(scan,1)
scan:click()
eq(W.busy(),true,"native button starts a scan")
advance(46)
eq(W.busy(),false,"timeout after no response")
eq(W.price(13457),32000,"timeout keeps previous scan")
advance(90000)
W.frame.scripts.OnUpdate(W.frame,1)
eq(W.price(13457),32000,"failed scans leave yesterday's prices usable")
Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id) if id==13457 then return 27000 end end}}}
W.invalidate()
eq(W.price(13457),27000,"Auctionator fallback")
W.init()
eq(W.price(13457),27000,"reload preserves provider priority after a day")
eq(W.frame:IsShown(),true,"frame active")
api("")
eq(W.frame:IsShown(),false,"frame closes")
print("Passed "..n.." assertions, all recipe and route integrity checks, and a full pricing and shopping pass.")
