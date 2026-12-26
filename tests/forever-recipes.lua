-- Exercise the optional list preference and scan bridge for supported versions.
local W=dofile("tests/client.lua")
assert(W.hasForeverRecipesBridge()==false,"no add-on API during startup")
local faction="Alliance"
local version,realm,rate="2.12.5","My Realm",0.05
local regional,rule=false,nil
function GetCurrentRegion() return 1 end
function GetRealmName() return realm end
function UnitFactionGroup(unit) return unit=="npc" and faction or "Alliance" end
function GetAuctionHouseDepositRate() return rate end
function RegionalUniqueNamesEnabled() return regional end
Enum={GameRule={PvPRuleset=1,RPRuleset=2,HardcoreRuleset=3}}
C_GameRules={IsGameRuleActive=function(id) return id==rule end}
C_AddOns={IsAddOnLoaded=function(name) return name=="ForeverRecipes" end,
    GetAddOnMetadata=function(name,field)
        assert(name=="ForeverRecipes" and field=="Version")
        return version
    end}
time=GetTime
ForeverRecipes={}
assert(W.hasForeverRecipesBridge()==true)
local loaded=C_AddOns.IsAddOnLoaded
C_AddOns.IsAddOnLoaded=function() return true,false end
assert(W.hasForeverRecipesBridge()==false,"the add-on is still loading")
W.preferRecipeSales()
assert(ForeverRecipesDB==nil)
C_AddOns.IsAddOnLoaded=function() return false,false end
assert(W.hasForeverRecipesBridge()==false)
C_AddOns.IsAddOnLoaded=function() error("not ready") end
assert(W.hasForeverRecipesBridge()==false)
C_AddOns.IsAddOnLoaded=loaded
for _,invalid in ipairs({"3.0.0","2.16.0","2.14.1","2.15","2.15.","2.15.01","2.15.3-rc1",
        "2.15.3.1","2.15.-1","v2.15.3","2x15x3","2.15.3 ","",false,21503}) do
    version=invalid
    assert(not W.hasForeverRecipesBridge(),tostring(invalid))
    W.preferRecipeSales()
    assert(ForeverRecipesDB==nil,"don't change an unknown schema")
end
for _,supported in ipairs({"2.13.0","2.14.0","2.15.0","2.15.1","2.15.2","2.15.3","2.15.4","2.15.5","2.15.12"}) do
    version=supported
    assert(W.hasForeverRecipesBridge(),version)
end
version="2.15.6"
assert(W.hasForeverRecipesBridge(),"installed companion version")
W.preferRecipeSales()
assert(ForeverRecipesDB.listDisplay.categories.right=="ahPrice","fresh install")
for _,choice in ipairs({"cost","off","profit","bestProfit","futureMode",false}) do
    local category={right=choice}
    ForeverRecipesDB={listDisplay={categories=category}}
    W.preferRecipeSales()
    assert(ForeverRecipesDB.listDisplay.categories==category and category.right==choice)
end
for _,db in ipairs({{listValueMode="cost"},{showListCraftCost=false},{showListCraftCost=true},
        {listDisplay=false},{listDisplay={categories="invalid"}},{professionSort="invalid"}}) do
    local display=db.listDisplay
    ForeverRecipesDB=db
    W.preferRecipeSales()
    assert(ForeverRecipesDB==db and db.listDisplay==display)
    if type(display)=="table" then assert(display.categories=="invalid") end
end
ForeverRecipesDB=false
W.preferRecipeSales()
assert(ForeverRecipesDB==false)
local api=C_AuctionHouse
local scans,log=0,""
local herb,potion,rare,other=13463,13457,8839,7068
local key="1:My Realm:Alliance"
local function old()
    return {market="0.05",scannedAt=clock-900,prices={[herb]=25,[rare]=33,[other]=44},
            older={[rare]=clock-9000,[herb]=clock-2000}}
end
local prior=old()
local records={[key]=prior,["1:My Realm:Horde"]=old()}
local profession={listDisplay={categories={right="cost"}}}
local display={categories={left="level"},appearance={right="profit"}}
ForeverRecipesDB={auctionPrices=records,otherSetting=66,listDisplay=display,professionSort={[171]=profession}}
W.note=function(message) log=message end
local complete=true
local results={{itemKey={itemID=herb},minPrice=500,totalQuantity=3},
    {itemKey={itemID=potion},minPrice=99999999,totalQuantity=1}}
function api.SendBrowseQuery() scans=scans+1 end
function api.GetBrowseResults() return results end
function api.HasFullBrowseResults() return complete end
function api.RequestMoreBrowseResults() error("unrequested page") end
local function start()
    advance(2)
    W.scan()
    assert(W.busy())
end
local function finish()
    send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    advance(.1)
    assert(not W.busy())
end
-- Loading the integration must not publish an already saved snapshot.
W.saveBrowseSnapshot({[herb]=999},1)
send("ADDON_LOADED","ForeverRecipes")
assert(display.categories.right=="ahPrice","late companion load")
display.categories.right=nil
send("PLAYER_LOGIN")
assert(ForeverRecipesDB.listDisplay==display and display.categories.right=="ahPrice","normal login")
assert(display.categories.left=="level" and display.appearance.right=="profit")
assert(ForeverRecipesDB.professionSort[171]==profession and profession.listDisplay.categories.right=="cost")
assert(records[key]==prior and scans==0)
send("AUCTION_HOUSE_SHOW")
start()
local startTime=clock
assert(records[key]==prior)
finish()
local shared=records[key]
assert(shared~=prior and shared.prices[herb]==500 and shared.prices[potion]==99999999,
    "Workshop Scan should supply ForeverRecipes with current lowest unit asks")
assert(scans==1 and log:find("ForeverRecipes") and log:find("100%%"))
assert(log:find("Shared with ForeverRecipes.",1,true) and log:find("Close the Auction House",1,true))
assert(shared.older[herb]==nil and shared.older[rare]==prior.older[rare])
assert(shared.prices[other]==44 and shared.older[other]==prior.scannedAt)
assert(shared.market=="0.05" and shared.scannedAt==startTime)
assert(shared.prices~=W.market.prices and W.market.prices[rare]==nil)
assert(prior.prices[herb]==25 and records["1:My Realm:Horde"].prices[herb]==25 and ForeverRecipesDB.otherSetting==66)
-- No cross-market replacement, in-flight publication, or stale clobber.
results[1].minPrice=600
complete=false
start()
send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(records[key]==shared and W.busy())
send("AUCTION_HOUSE_BROWSE_FAILURE")
assert(not W.busy() and records[key]==shared)
complete=true
start()
rate=0.15
finish()
assert(records[key]==shared)
start() finish()
assert(records[key]==shared)
rate=0.05
start()
realm="Different Realm"
finish()
assert(not records["1:Different Realm:Alliance"])
realm="My Realm"
start()
shared.scannedAt=clock+1
finish()
assert(records[key]==shared and W.price(herb)==600)
shared.scannedAt=clock-10
start()
shared.scannedAt=clock
finish()
assert(records[key]==shared,"do not replace a scan from the same second")
shared.scannedAt=clock-10
faction="Neutral"
start() finish()
assert(records[key]==shared)
assert(W.hasForeverRecipesBridge()==true,"the bridge check is independent of the market")
faction="Alliance"
for _,provider in ipairs({"Auctionator","AuctionMaster","TSM_API"}) do
    _G[provider]={}
    assert(W.hasForeverRecipesBridge()==true,"a price provider must not block recipe selection")
    start() finish()
    _G[provider]=nil
    assert(records[key]==shared)
end
start()
TSM_API={}
finish()
TSM_API=nil
assert(records[key]==shared,"a new price provider takes precedence during a scan")
start()
C_AddOns.IsAddOnLoaded=function(name) return name=="ForeverRecipes" or name=="TradeSkillMaster",true end
finish()
assert(records[key]==shared and W.hasForeverRecipesBridge()==true,"recheck providers at commit")
C_AddOns.IsAddOnLoaded=loaded
SlashCmdList.CRAFTINGWORKSHOP("foreverrecipes off")
assert(W.hasForeverRecipesBridge()==true)
start() finish()
assert(records[key]==shared)
SlashCmdList.CRAFTINGWORKSHOP("foreverrecipes on")
version="3.0.0"
assert(W.hasForeverRecipesBridge()==false)
start() finish()
assert(records[key]==shared)
version="2.13.0"
local metadata=C_AddOns.GetAddOnMetadata
C_AddOns.GetAddOnMetadata=function() error("addon metadata unavailable") end
assert(W.hasForeverRecipesBridge()==false)
start() finish()
assert(records[key]==shared)
C_AddOns.GetAddOnMetadata=metadata
assert(W.hasForeverRecipesBridge()==true)
start()
version="3.0.0"
finish()
assert(records[key]==shared,"version changed during scan")
version="2.13.0"
records[key]={unexpected=true}
start() finish()
assert(records[key].unexpected and W.price(herb)==600)
-- Reject the entire destination if any ID, quote or age is invalid.
-- Even prices that the new scan would replace must pass validation.
local function malformed(change)
    local prior=old()
    change(prior)
    records[key]=prior
    start() finish()
    assert(records[key]==prior and W.price(herb)==600,"invalid destination replaced or blocked local scan")
end
for _,value in ipairs({0/0,math.huge,-math.huge,0,-1,"42",false}) do
    malformed(function(p) p.scannedAt=value end)
    malformed(function(p) p.prices[herb]=value end)
    malformed(function(p) p.older[herb]=value end)
end
for _,id in ipairs({0,-1,1.5,math.huge,"13463"}) do
    malformed(function(p) p.prices[id]=10 end)
end
malformed(function(p) p.older[rare]=p.scannedAt+1 end)
malformed(function(p) p.older[potion]=p.scannedAt-1 end)
malformed(function(p) p.older=false end)
malformed(function(p) p.prices=false end)
-- Preserve an unfamiliar price record even if the patch version matches.
version="2.15.12"
malformed(function(p) p.extraPrices={[herb]=200} end)
records[key]=shared
-- A bad or rolled-back local clock must not make old quotes look new.
for _,badTime in ipairs({0/0,math.huge,-1,"bad"}) do
    time=function() return badTime end
    start() finish()
    assert(records[key]==shared)
end
time=GetTime
start()
time=function() return clock-1 end
finish()
assert(records[key]==shared)
time=GetTime
start()
time=function() return clock+86400 end
finish()
assert(records[key]==shared)
time=GetTime
records[key]=nil
for _,badRate in ipairs({0/0,math.huge,-1}) do
    rate=badRate
    start() finish()
    assert(records[key]==nil)
end
records[key]=shared
rate=0.05
time=function() error("clock unavailable") end
start() finish()
assert(records[key]==shared and W.price(herb)==600)
time=GetTime
-- Exercise export validation directly, bypassing the scanner's own checks.
local function rejected(prices,sharedTask,uncommitted)
    local task={house="Alliance",prices=prices,shared=sharedTask}
    W.prepareRecipePrices(task)
    if not uncommitted then W.saveBrowseSnapshot(prices,1) end
    assert(not W.shareRecipePrices(task):find("Shared with",1,true) and records[key]==shared)
end
rejected({[herb]=100},true)
rejected({[herb]=100},false,true)
rejected({})
for _,badPrice in ipairs({0/0,math.huge,-1,0,"1",false}) do
    rejected({[herb]=100,[potion]=badPrice})
end
for _,badID in ipairs({0,1.25,"13463",math.huge}) do
    rejected({[herb]=100,[badID]=25})
end
-- Regional identities, no previous snapshot and no deposit API.
regional,rule,rate=true,1,nil
ForeverRecipesDB={otherSetting="untouched"}
start() finish()
local fresh=ForeverRecipesDB.auctionPrices["1:PvP:Alliance"]
assert(fresh and fresh.market=="default" and fresh.prices[herb]==600 and fresh.older==nil)
assert(ForeverRecipesDB.otherSetting=="untouched")
-- The previous version still supports the same defaults and price export.
version="2.12.5"
W.preferRecipeSales()
assert(ForeverRecipesDB.listDisplay.categories.right=="ahPrice")
-- Replication supplies fractional unit prices. Round up only for the export.
api.SendBrowseQuery=nil
auctionRows={{herb,3,1000}}
start()
send("REPLICATE_ITEM_LIST_UPDATE")
assert(W.price(herb)==1000/3 and ForeverRecipesDB.auctionPrices["1:PvP:Alliance"].prices[herb]==334)
print("Passed ForeverRecipes export, older quotes, prices, markets, failures and opt-out.")
