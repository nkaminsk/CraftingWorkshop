-- Run from the addon directory with lua tests/auction-integrity.lua ./
-- Model a second scanner calling the same post-hooked replication API.
local requests=0
function hooksecurefunc(api,key,after)
    assert(api==C_AuctionHouse and key=="ReplicateItems")
    local original=api[key]
    api[key]=function(...)
        requests=requests+1
        original(...)
        after(...)
    end
end
local W=dofile("tests/client.lua")
local api=C_AuctionHouse
local herb,fire=13463,7068
local event="REPLICATE_ITEM_LIST_UPDATE"
local checks=0
local function eq(got,want,why)
    assert(got==want,why.." (got "..tostring(got)..", wanted "..tostring(want)..")")
    checks=checks+1
end
W.note=function() end
send("AUCTION_HOUSE_SHOW")

-- advance() normally drains all zero-delay jobs immediately. At ten FPS
-- each chunk instead gets its own frame, with a whole-second server clock.
local after=C_Timer.After
C_Timer.After=function(delay,fn) after(math.max(delay,.1),fn) end
GetServerTime=function() return math.floor(GetTime()) end
local count,reads,first,rest
api.GetNumReplicateItems=function() return count end
api.GetReplicateItemInfo=function(i)
    reads=reads+1
    local row=i==0 and first or rest
    return nil,nil,row[2],1,nil,1,nil,0,0,row[3],0,nil,nil,row[5],nil,row[4],row[1],true
end
local started,tick,prior,stamp
local function begin(total,other,shared)
    advance(901)
    count,reads,first,rest=total,0,{herb,2,8000,0},other
    started,tick,prior,stamp=W.now(),GetTime(),W.market.prices,W.market.stamp
    if shared then api.ReplicateItems() else W.scan() end
    eq(W.busy(),true,"request accepted")
end
local function finished(label)
    eq(W.busy(),false,label.." releases scanner")
    eq(CraftingWorkshopScanDB.lastScan,started,label.." cooldown dates from request")
    local elapsed=math.min(W.now()-started,GetTime()-tick)
    eq(W.fullCooldown(),900-elapsed,label.." respects both clocks")
end
local function discarded(label)
    finished(label)
    eq(W.market.prices,prior,label.." keeps previous snapshot")
    eq(W.market.stamp,stamp,label.." cannot refresh old prices")
end

-- A late reply followed by more than 45 seconds of steady progress is
-- still one successful request. No partially populated book is visible.
W.saveCheck(herb,{2500,1})
begin(192000,{herb,1,4000,0},true)
advance(44)
send(event)
for frame=1,20 do advance(.1) end
eq(W.price(herb),2500,"partial prices stay private")
for frame=21,600 do
    if not W.busy() then break end
    advance(.1)
end
finished("slow shared read")
eq(requests,1,"no retry while reading")
eq(reads,count,"read each listing once")
eq(W.market.books[herb][2],count+1,"publish all units together")

-- Sale status is result 16. Sold entries affect neither asks nor supply.
for _,owner in ipairs({"Other","Alchemist"}) do
    begin(2,{herb,10,10,1,owner})
    send(event)
    finished("sold listing")
    eq(W.price(herb),4000,"sold listing cannot lower the ask")
    eq(table.concat(W.market.books[herb],","),"4000,2","sold units excluded from purchases")
    eq(W.market.owned[herb],nil,"sold units excluded from owned stock")
end

-- The first row is good. A malformed second row must invalidate the
-- entire read, including when NaN would pass ordinary range checks.
local function invalid(field,value)
    local row={fire,2,600,0}
    local total=2
    if field==4 then total=value else row[field]=value end
    local label=({"item ID","quantity","buyout","row total"})[field].." "..tostring(value)
    begin(total,row)
    send(event)
    discarded(label)
    if field==4 then eq(reads,0,label.." rejected before reading") end
end
for field=1,4 do
    invalid(field,nil)
    if field~=3 then invalid(field,0) end -- zero buyout is a valid bid-only listing
    for _,value in ipairs({-1,1.5,math.huge,0/0,"2"}) do invalid(field,value) end
end

-- Another request can replace Blizzard's buffer without changing its size.
begin(2000,{herb,1,2000,0})
send(event)
eq(reads>0 and reads<count,true,"interruption happens between chunks")
api.ReplicateItems()
first,rest={fire,1,500,0},{fire,1,500,0}
send(event)
for i=1,5 do advance(.1) end
discarded("same-size buffer replacement")

begin(2000,{herb,1,2000,0})
send(event)
local faction=UnitFactionGroup
UnitFactionGroup=function() error("auctioneer unavailable") end
advance(.1)
UnitFactionGroup=faction
discarded("market lookup exception between chunks")
begin(2,{herb,1,2000,0})
local info=api.GetReplicateItemInfo
api.GetReplicateItemInfo=function(i)
    if i==1 then count=3 end
    return info(i)
end
send(event)
api.GetReplicateItemInfo=info
discarded("size changed during the final chunk")

begin(2,{herb,1,2000,7})
send(event)
discarded("unknown sale status")
print("Passed "..checks.." auction snapshot integrity assertions.")
