-- Run with Lua 5.1 from the addon directory. Model Blizzard's post-hook:
-- the caller makes exactly one request and the observer gets no result.
local checks,requests,registrations,reads,writes=0,0,0,0,0
local function eq(got,want,why)
    assert(got==want,why.." (got "..tostring(got)..", wanted "..tostring(want)..")")
    checks=checks+1
end
local function contains(value,part) return value:find(part,1,true)~=nil end
local event="REPLICATE_ITEM_LIST_UPDATE"
local herb,potion,fire=13463,13457,7068
local sync,refused,notify
function hooksecurefunc(api,name,after)
    assert(api==C_AuctionHouse and name=="ReplicateItems")
    registrations=registrations+1
    local original=api[name]
    api[name]=function(...)
        requests=requests+1
        original(...)
        if sync then send(event) end
        after(...)
        if refused then return false end
    end
end
local provider={API={v1={
    RegisterForDBUpdate=function(caller,callback)
        assert(caller=="CraftingWorkshop" and type(callback)=="function")
        notify=callback
    end,
    GetAuctionPriceByItemID=function(_,id) if id==herb then return 999 end end,
}}}
-- Auctionator already loaded before Workshop. Its full scan calls the
-- standard client method directly. A DB update can also be incremental.
local scanner={InitiateScan=function() C_AuctionHouse.ReplicateItems() end}
Auctionator,AuctionatorFullScanFrameMixin=provider,scanner
local W=dofile("tests/client.lua")
local command=SlashCmdList.CRAFTINGWORKSHOP
local api=C_AuctionHouse
local save=W.saveSnapshot
W.saveSnapshot=function(...)
    writes=writes+1
    return save(...)
end
local note
W.note=function(text) note=text end
local function open() send("AUCTION_HOUSE_SHOW") end
local function close() send("AUCTION_HOUSE_CLOSED") end
local function reply() send(event) advance(.01) end
local function ready()
    advance(901)
    local b=AuctionHouseFrame.children[1]
    b.scripts.OnUpdate(b,1)
    return b
end
local burst
api.GetReplicateItemInfo=function(i)
    reads=reads+1
    local row=auctionRows[i+1]
    if burst then send(event) end
    return nil,nil,row[2],1,nil,1,nil,0,0,row[3],0,nil,nil,row[4],row[5],0,row[1],true
end
send("PLAYER_LOGIN")
send("ADDON_LOADED","Blizzard_AuctionHouseUI")
open()
open()
local b=AuctionHouseFrame.children[1]
eq(registrations,1,"one secure observer")
eq(#AuctionHouseFrame.children,1,"at most one Workshop control")
eq(b:IsVisible(),false,"no second button alongside Auctionator")
command("scan")
eq(contains(note,"Auctionator's Full Scan"),true,"directions for installed scanner")
eq(W.frame,nil,"no Workshop popup")
W.scan()
eq(requests,0,"opening, slash directions and hidden shortcut cannot scan")
eq(W.price(herb),999,"API provides fallback while waiting for a scan")
eq(contains(W.priceStatus(),"Full Scan"),true,"unscanned header directs to the available scanner")
auctionRows={{herb,1,33}}
notify()
send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
reply()
advance(1)
eq(writes,0,"DB and unsolicited cache updates do not publish a scan")
eq(reads,0,"never inspect a prior listing buffer")
eq(W.fullCooldown(),0,"normal shopping has no scan cooldown")

auctionRows={{herb,3,301},{herb,2,100,"Alchemist"},{herb,3,360},
    {herb,1,191},{herb,5,1500},{herb,1,500},{potion,1,31000}}
for i=8,1607 do auctionRows[i]={fire,1,300} end
local started=clock
scanner:InitiateScan()
eq(W.busy(),true,"sharing starts on the native call")
eq(requests,1,"no duplicate request")
eq(reads,0,"wait for response before reading listings")
eq(W.fullCooldown(),900,"reserve the cooldown on the observed request")
command("auctionator off")
eq(b:IsVisible(),true,"opt-out restores the button")
eq(b.enabled,false,"cannot compete with a running scanner")
eq(W.price(herb),nil,"disabled API fallback")
W.scan()
eq(requests,1,"click guard during a shared scan")
command("auctionator on")
advance(2)
send(event)
send(event)
eq(W.fullCooldown(),898,"count down from the shared request")
eq(reads,0,"leave first frame for original scanner")
eq(writes,0,"no partial snapshot")
burst=true
advance(.01)
burst=false
eq(W.busy(),false,"reentrant cache updates do not abort the read")
eq(reads,#auctionRows,"read each listing once")
eq(writes,1,"one atomic write")
eq(requests,1,"still exactly one network request")
eq(W.market.shared,true,"source recorded")
eq(W.price(herb),50,"asking price includes own listings")
eq(W.market.owned[herb],2,"own units identified")
eq(W.market.books[herb][1],301/3,"fractional unit price and own exclusion")
eq(W.cost(herb).price,301/3,"crafting uses buyable shared supply")
eq(W.forAmount(herb,4).total,421,"crafting consumes more than one shared price level")
eq(#W.market.books[herb],8,"four best buyable prices")
eq(W.market.books[fire][2],1600,"do not double quantities on cache events")
eq(contains(W.quoteLabel(herb,select(2,W.price(herb))),"Shared scan"),true,"item source")
eq(contains(W.priceStatus(),"Shared scan"),true,"saved source")
eq(CraftingWorkshopScanDB.lastScan,started,"account stores request time")
for key in pairs(CraftingWorkshopScanDB) do eq(key,"lastScan","no account-wide price or plan") end
local saved=W.market.stamp
advance(7)
auctionRows={{herb,1,1}}
notify()
reply()
advance(1)
eq(W.market.stamp,saved,"incremental update cannot refresh a full scan")
eq(W.price(herb),50,"late events leave native results intact")
eq(writes,1,"no second commit")
command("auctionator off")
eq(b.enabled,false,"cooldown survives opt-out")
eq(contains(b.text,"Workshop "),true,"branded cooldown")
W.scan()
eq(requests,1,"manual scan blocked during shared cooldown")
close()
local originalDB=CraftingWorkshopDB
CraftingWorkshopDB=nil
W.init()
eq(W.fullCooldown()>0,true,"another character respects account cooldown")
eq(W.market.stamp,nil,"other character does not inherit prices")
eq(W.market.shared,nil,"other character does not inherit the source")
CraftingWorkshopDB=originalDB
W.init()
eq(W.market.stamp,saved,"original character retains snapshot")
eq(W.market.shared,true,"shared origin survives reload")
open()
ready()
eq(b.text,"Workshop Scan","standalone label")
eq(b.enabled,true,"standalone ready")
command("scan")
eq(contains(note,"Workshop Scan"),true,"standalone directions")
eq(requests,1,"directions never scan")
sync=true
b:click()
sync=false
eq(requests,2,"single standalone request with observer")
eq(W.busy(),false,"own post-hook cannot re-arm a synchronous result")
eq(writes,2,"own scan committed once")
eq(W.market.shared,nil,"own scan resets shared origin")
eq(contains(W.priceStatus(),"Full scan"),true,"standalone status")
eq(W.price(herb),1,"newest complete read wins")
ready()
sync=true
refused=true
b:click()
refused=false
sync=false
eq(writes,2,"synchronous cache event cannot publish a rejected request")
eq(W.fullCooldown(),0,"rejected standalone request does not start cooldown")
eq(W.busy(),false,"rejected standalone post-hook does not linger")

-- A compatible scanner can share the native buffer even with the
-- Auctionator price API turned off, including at a neutral auctioneer.
local faction="Neutral"
function UnitFactionGroup(who) return who=="npc" and faction or "Alliance" end
auctionRows={{herb,1,4210}}
api.ReplicateItems()
eq(b.enabled,false,"generic full scan disables manual scan")
reply()
eq(W.market.shared,true,"other compatible scans work with API disabled")
eq(W.marketKey(),"Blackwater","actual auctioneer selects price book")
eq(W.price(herb),4210,"neutral quote from full scan")
eq(W.db.markets.Alliance.prices[herb],1,"faction snapshot untouched")
eq(W.canUseAuctionator(),false,"no neutral API fallback")
local neutralTime=W.market.stamp
ready()
api.ReplicateItems()
send(event)
faction="Alliance"
advance(.01)
eq(W.market.stamp,neutralTime,"changed auctioneer before shared read")
eq(W.marketKey(),"Blackwater","failed scan leaves selected market")
eq(W.busy(),false,"lost auctioneer releases read")
ready()
api.ReplicateItems()
send(event)
close()
open()
advance(.1)
eq(W.market.stamp,neutralTime,"close cancels deferred shared read")
eq(W.busy(),false,"reopening never resumes a scan")
ready()
auctionRows={{herb,1,22},{nil,1,200}}
api.ReplicateItems()
reply()
eq(W.market.stamp,neutralTime,"incomplete buffer cannot change timestamp")
eq(W.marketKey(),"Blackwater","incomplete data cannot switch markets")
eq(W.db.markets.Alliance.prices[herb],1,"incomplete data cannot erase old prices")
ready()
api.ReplicateItems()
advance(46)
eq(W.busy(),false,"no reply releases observer")
eq(W.fullCooldown(),854,"no reply cannot prove the server rejected the request")
eq(b.enabled,false,"no immediate retry after timeout")
command("scan")
eq(contains(note,"timed out"),true,"shared timeout visible on request")
eq(contains(note,"14:14"),true,"shared cooldown visible on request")
reply()
eq(writes,3,"late reply ignored")
ready()
close()
api.ReplicateItems()
reply()
open()
reply()
eq(W.busy(),false,"offsite request discarded")
eq(writes,3,"offsite and unpaired events ignored")
close()
Enum={PlayerInteractionType={Auctioneer=21}}
local atAuctioneer=false
C_PlayerInteractionManager={IsInteractingWithNpcOfType=function() return atAuctioneer end}
api.ReplicateItems()
atAuctioneer=true
open()
reply()
eq(writes,3,"offsite call just before opening is rejected when interaction is known")
eq(W.busy(),false,"no stale request after interaction changes")

-- The provider may load late. A price API alone never hides the shortcut.
AuctionatorFullScanFrameMixin=nil
command("auctionator on")
send("ADDON_LOADED","Auctionator")
eq(b:IsVisible(),true,"price-only integration keeps standalone scan")
AuctionatorFullScanFrameMixin=scanner
send("ADDON_LOADED","Auctionator")
eq(b:IsVisible(),false,"full scanner arriving late hides duplicate")
close()
auctionRows={{herb,1,730}}
local before=requests
scanner:InitiateScan()
open()
reply()
eq(requests,before+1,"one automatic scan just before Workshop's show event")
eq(registrations,1,"opening repeatedly has one observer")
eq(writes,4,"early scan accepted exactly once")
eq(W.price(herb),730,"auto scan reaches crafting data")
eq(W.marketKey(),"Alliance","faction market restored")
eq(W.frame,nil,"never opens the Workshop window")
close()
ready()
AuctionHouseFrame:Hide()
open()
api.ReplicateItems()
AuctionHouseFrame:Show()
advance(.01)
eq(W.busy(),true,"native frame appears one tick after automatic request")
reply()
eq(writes,5,"deferred-show scan committed")
close()
ready()
auctionRows={{herb,1,888}}
api.ReplicateItems()
close()
open()
reply()
eq(writes,5,"an abandoned early request cannot follow the player to a new session")
close()

-- Auctionator 359 has both mixins even when its Full Scan button only
-- issues browse queries. Check the configured mode without changing it.
ready()
local replicate=false
provider.Config={Options={REPLICATE_SCAN="replicate_scan_3"},Get=function(key)
    assert(key=="replicate_scan_3")
    return replicate
end}
open()
eq(b:IsVisible(),true,"browse-only scanner keeps Workshop Scan")
eq(contains(W.scanHint(),"Workshop Scan"),true,"direct users to a listing scan")
eq(W.auctionatorPrice(herb),999,"incremental mode retains fallback prices")
local prior=requests
b:click()
reply()
eq(requests,prior+1,"one explicit request in incremental mode")
eq(W.price(herb),888,"Workshop collects listings in incremental mode")
eq(W.market.shared,nil,"standalone scan ownership in incremental mode")
close()
replicate=true
open()
eq(b:IsVisible(),false,"replication mode hides the redundant button")
eq(contains(W.scanHint(),"Auctionator's Full Scan"),true,"replication mode uses Auctionator")
replicate=false
command("scan")
eq(b:IsVisible(),true,"asking for the current scanner restores a hidden button after a mode change")
eq(contains(note,"cooldown"),true,"scanner switch does not imply another scan is available")
ready()
command("scan")
eq(contains(note,"Workshop Scan"),true,"directions match visible scanner")
close()
provider.Config.Get=function() error("config unavailable") end
open()
eq(b:IsVisible(),true,"failed mode lookup restores the native shortcut")
close()
provider.Config=nil

-- When secure observation is unavailable, the native button must remain.
CraftingWorkshopDB,CraftingWorkshopScanDB=nil,nil
hooksecurefunc=function() error("unavailable") end
local standalone=dofile("tests/client.lua")
open()
local fallback=find("Workshop Scan","Button")
eq(fallback.enabled,true,"failed installation preserves scanner")
eq(standalone.price(herb),999,"price API remains available")
auctionRows={{herb,1,660}}
scanner:InitiateScan()
reply()
eq(standalone.market.stamp,nil,"no uncontrolled capture without observer")
fallback:click()
reply()
eq(standalone.price(herb),660,"own scan works without hook support")
eq(standalone.market.shared,nil,"fallback marked correctly")
print("Passed "..checks.." shared scan and duplicate prevention assertions.")
