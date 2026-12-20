-- Run under Lua 5.1 from the addon directory with: lua tests/auctions.lua ./
local W=dofile("tests/client.lua")
local assertions = 0
local function equal(actual,expected,message)
    assert(actual==expected,message.." (got "..tostring(actual)..", expected "..tostring(expected)..")")
    assertions=assertions+1
end
local function invisible(label)
    return not pcall(find,label,"Button")
end
local function click(label)
    find(label,"Button"):click()
end
local AH=C_AuctionHouse
local command=SlashCmdList.CRAFTINGWORKSHOP
local scanEvent="REPLICATE_ITEM_LIST_UPDATE"
local herb,potion,fire,vial=13463,13457,7068,8925
local throttled=true
AH.IsThrottledMessageSystemReady=function() return not throttled end
command("Greater Fire Protection Potion")
equal(W.frame.selectedTab,1,"recipe tab")
equal(#W.frame.Tabs,3,"three Workshop tabs")
equal(W.price(herb),nil,"empty database")
equal(Auctionator,nil,"no plugin")
equal(invisible("Workshop Scan"),true,"no live button offsite")
send("AUCTION_HOUSE_SHOW")
local button=AuctionHouseFrame.children[1]
equal(button.enabled,false,"button unavailable while throttled")
W.scan()
equal(W.busy(),false,"respect throttle")
equal(W.fullCooldown(),0,"throttle does not use cooldown")
throttled=false
button.scripts.OnUpdate(button,1)
auctionRows={{potion,1,30000},{fire,1,16000},{herb,2,10000},{herb,4,0},{herb,3,18000},
    {herb,1,5200},{herb,20,200000},{herb,3,14700},{herb,8,39200},{herb,1,3900}}
click("Workshop Scan")
send(scanEvent)
equal(W.market.checked[herb],nil,"snapshot supersedes previous quotes")
equal(table.concat(W.market.books[herb],","),"3900,1,4900,11,5000,2,5200,1","bounded sorted price levels")
equal(W.evaluate(W.byID[17574]).profit,8100,"built-in scan powers profit")
equal(W.fullCooldown(),900,"full cooldown")

local function tryFull(rows)
    advance(901)
    auctionRows=rows
    W.scan()
    send(scanEvent)
end
tryFull({{herb,1,1100},{nil,1,2000}})
equal(W.price(herb),3900,"invalid ID cannot erase snapshot")
equal(W.price(potion),30000,"invalid snapshot keeps unmentioned price")
local original=AH.GetReplicateItemInfo
AH.GetReplicateItemInfo=function() error("simulated auction API error") end
tryFull({{herb,1,500}})
equal(W.busy(),false,"exception releases scanner")
equal(W.price(herb),3900,"exception leaves price")
AH.GetReplicateItemInfo=original
local many={}
for i=1,1200 do many[i]={herb,1,2000} end
tryFull(many)
table.remove(many)
advance(.01)
equal(W.busy(),false,"changed size cancels scan")
equal(W.price(herb),3900,"changed size cannot partly commit")
many[1]={herb,1,3900}
for i=2,#many do many[i]={herb,1,4200} end
tryFull(many)
send(scanEvent)
advance(.01)
equal(W.price(herb),3900,"repeated cache event keeps lowest price")
equal(W.market.books[herb][4],#many-1,"repeated cache event neither aborts nor duplicates a chunk")
equal(W.busy(),false,"completed after repeated event")
tryFull({})
equal(W.price(herb),3900,"empty snapshot")
tryFull({{herb,1,0}})
equal(W.price(herb),3900,"only bids in full snapshot")

-- A fresh scan with no buyout beats fallback data.
local fallback,notifications,calls,subscriptions=8400,nil,0,0
Auctionator={API={v1={
    RegisterForDBUpdate=function(caller,fn)
        assert(caller=="CraftingWorkshop")
        notifications=fn
        subscriptions=subscriptions+1
    end,
    GetAuctionPriceByItemID=function(caller,id)
        assert(caller=="CraftingWorkshop")
        calls=calls+1
        if id==herb then return fallback end
    end,
}}}
send("ADDON_LOADED","Auctionator")
send("ADDON_LOADED","Auctionator")
equal(subscriptions,1,"register once on addon arrival")
equal(W.price(herb),3900,"native price beats Auctionator")
equal(W.auctionatorPrice(herb),8400,"optional comparison")
tryFull({{potion,1,30000}})
equal(W.price(herb),nil,"no false fallback on confirmed unlisted item")
equal(W.price(potion),30000,"other items keep native price")
advance(86400)
equal(W.price(herb),8400,"expired full scan falls back")
fallback=8100
notifications()
advance(.6)
equal(W.price(herb),8100,"external update invalidates cache")
command("auctionator off")
local before=calls
equal(W.price(herb),nil,"user may disable external prices")
notifications()
advance(1)
equal(calls,before,"no reads when disabled")
command("auctionator on")
equal(W.price(herb),8100,"re-enable external integration")
W.db.neutral=true
W.useMarket()
before=calls
equal(W.price(herb),nil,"neutral has no external prices")
equal(W.auctionatorPrice(herb),nil,"neutral has no external comparison")
equal(calls,before,"neutral never queries faction plugin")
W.db.neutral=false
W.useMarket()
Auctionator.API.v1.GetAuctionPriceByItemID=function() error("offline") end
W.invalidate()
equal(W.price(herb),nil,"broken external addon cannot break Workshop")
Auctionator=nil

-- Legacy checks have independent lifetimes even with the panel closed.
W.saveCheck(herb,{1000,4})
advance(86400)
equal(W.price(herb),nil,"expire item without open frame refresh")
W.saveCheck(herb,{900,8})
advance(3600)
W.saveCheck(fire,{9000,4})
advance(86400-3600)
equal(W.cost(herb).price,nil,"old check expires")
equal(W.price(fire),9000,"later check retains its own lifetime")

-- Shopping, vendor and map integrations.
W.db.plan={[17574]=2}
command("plan")
materialButton(herb):click()
equal(invisible("Search in AH"),true,"no shopping search")
equal(W.frame:IsShown(),true,"material click stays in Workshop")
bags[herb],bags[fire],bags[vial]=2,2,2
send("BAG_UPDATE_DELAYED")
advance(.3)
equal(invisible("Search in AH"),true,"shopping refresh on bag changes")
W.db.shops[vial]={name="Quartermaster",zone="Elsewhere",limited=false,price=300}
W.scanVendor()
equal(W.vendorPrice(vial),300,"keep cheaper unlimited vendor")
local spot=W.findSources(W.byID[17574],herb)[1]
local pins,removed={},{}
TomTom={
    WaypointExists=function() return false end,
    AddWaypoint=function(self,map,x,y,opts)
        local uid={map=map,x=x,y=y,options=opts}
        pins[#pins+1]=uid
        return uid
    end,
    RemoveWaypoint=function(self,uid) removed[#removed+1]=uid end,
}
W.pin(spot)
equal(#pins,1,"TomTom preferred")
equal(lastPin,nil,"no duplicate native waypoint")
equal(pins[1].options.persistent,false,"temporary waypoint")
equal(pins[1].options.crazy,true,"TomTom arrow")
equal(pins[1].options.title:find("Dreamfoil")~=nil,true,"pin names the material")
W.pin(spot)
equal(removed[1],pins[1],"only earlier Workshop waypoint removed")
equal(pins[1].x~=pins[2].x,true,"second location")
TomTom.AddWaypoint=function() return nil end
W.pin(spot)
equal(lastPin.map,spot.map,"failed TomTom falls back to native")
equal(removed[2],pins[2],"previous Workshop pin removed on fallback")

-- TomTom returns the original UID when the same map, coordinates and
-- title already exist. Never adopt another pin or a user's replacement.
local userPin,temporary,other = {arrivaldistance=17},{arrivaldistance=9},{}
local arrow,distance
local exists,uid,deleted = true,userPin
TomTom={
    RegisterCallback=function(owner,event,fn)
        assert(event=="WaypointRemoved")
        deleted=fn
    end,
    WaypointExists=function(self,map,x,y,title)
        assert(self==TomTom and map==spot.map and title:find("Dreamfoil"))
        return exists
    end,
    AddWaypoint=function() return uid end,
    SetCrazyArrow=function(_,pin,arrival) arrow,distance=pin,arrival end,
    RemoveWaypoint=function(self,key) removed[#removed+1]=key end,
}
W.pin(spot)
equal(arrow,userPin,"select an existing TomTom pin without taking ownership")
equal(distance,17,"keep its configured arrival distance")
exists,uid=false,temporary
W.pin(spot)
equal(#removed,2,"leave a pre-existing user pin intact")
exists=true
W.pin({map=spot.map,item=herb,title=spot.title,points={spot.points[1],spot.points[2]}})
equal(arrow,temporary,"reselect the existing temporary pin after changing arrow targets")
exists,uid=false,other
W.pin(spot)
equal(removed[3],temporary,"reselecting our own point retains ownership")
deleted("WaypointRemoved",other)
uid={}
W.pin(spot)
equal(#removed,3,"don't delete a replacement after external removal")
local saved=uid
TomTom.UIDIsSaved=function(self,key) return key==saved end
uid={}
W.pin(spot)
equal(#removed,3,"preserve a temporary pin the player later saved")
TomTom.WaypointExists=nil
uid=userPin
W.pin(spot)
uid={}
W.pin(spot)
equal(removed[#removed]~=userPin,true,"an older provider cannot prove ownership of a reused pin")

-- Upgrade both the current and inactive house without refreshing old quotes.
local oldTime = clock-14*86400
CraftingWorkshopDB={
    markets={Alliance={prices={[herb]=3300,[fire]=8200},books={[fire]={8200,3}},owned={[fire]=1},
        checked={[fire]=clock-30},itemCount=2,stamp=oldTime,overrides={[fire]=9000}},
        Blackwater={overrides={[herb]=5555},prices={[herb]=4210},stamp=clock-60}},
    plan={[17574]=2}, known={[17574]=true},runs={[17574]={[1447]={count=123}}},
    sales={{item=potion,each=12345}},shops={[vial]={name="Seller",price=400}},
}
W.init()
equal(W.db.runs,nil,"remove old timed samples")
equal(W.market.overrides,nil,"remove old faction overrides")
equal(W.db.markets.Blackwater.overrides,nil,"remove old neutral overrides")
equal(W.price(herb),nil,"old expired snapshot not revived")
equal(W.price(fire),8200,"recent check preserved")
equal(W.market.books[fire][2],3,"price levels preserved")
equal(W.market.owned[fire],1,"ownership preserved")
equal(W.db.markets.Blackwater.prices[herb],4210,"other market preserved")
equal(W.db.shops[vial].price,400,"merchant preserved")
equal(W.db.sales[1].each,12345,"unrelated old data untouched")
equal(W.db.plan[17574],2,"plan preserved")
equal(W.status(W.byID[17574]),"Learned","learned recipes preserved")
W.init()
equal(W.market.stamp,oldTime,"second load idempotent")
equal(W.price(fire),8200,"native price survives second load")
print("Passed "..assertions.." auction, integration and migration assertions.")
