-- Reproduce updates on the real Auction House button. No automatic scans.
local W=dofile("tests/client.lua")
local api=C_AuctionHouse
local calls,requests,logs=0,0,{}
local complete,allRows=false,{}
local function page()
    local rows={}
    for i=1,200 do
        local row={itemKey={itemID=13457},minPrice=2000+#allRows,totalQuantity=5}
        rows[i]=row
        allRows[#allRows+1]=row
    end
    return rows
end
W.note=function(text) logs[#logs+1]=text end
api.ReplicateItems=function() error("browse must take priority") end
api.SendBrowseQuery=function() calls=calls+1 end
api.RequestMoreBrowseResults=function() requests=requests+1 end
api.HasFullBrowseResults=function() return complete end
api.GetBrowseResults=function() return allRows end
CraftingWorkshopScanDB.lastScan=clock
send("AUCTION_HOUSE_SHOW")
local b=find("Workshop Scan","Button")
assert(b.enabled and calls==0)
-- A previous successful scan is the only baseline for percentage estimates.
W.market.browseRows=2000
b:click()
assert(calls==1 and #logs==1 and logs[1]:find("started") and not b.enabled)
assert(b.text:find("0%",1,true))
local previous=0
for i=1,10 do
    local rows=page()
    complete=i==10
    if i==1 then send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    else send("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",rows) end
    for n=1,20 do send("REPLICATE_ITEM_LIST_UPDATE") end
    if not complete then
        local percent=tonumber(b.text:match("(%d+)%%"))
        assert(percent and percent>previous and percent<100)
        previous=percent
    else
        assert(b.text:find("Pricing") and W.scanStatus():find("2000"))
    end
    assert(not b.enabled and requests==i-1 and calls==1)
    assert(not W.market.stamp and W.price(13457)==2000,"show prices before stamping the full scan")
    advance(1)
end
assert(b.text=="Workshop 100%" and not b.enabled and W.market.prices[13457]==2000)
assert(#logs==5,"one chat line for start, each quarter and finish")
-- Ten equally sized pages cross the first and third quarters at 30 and 80.
for i,value in ipairs({30,50,80,100}) do
    assert(logs[i+1]:find(value.."%",1,true),logs[i+1])
end
advance(2)
b.scripts.OnUpdate(b,2)
assert(b.text=="Workshop Scan" and b.enabled and calls==1 and requests==9)
b:click()
send("AUCTION_HOUSE_BROWSE_FAILURE")
assert(#logs==7 and logs[7]:find("Prices unchanged",1,true))
assert(not W.busy() and b.enabled and W.market.prices[13457]==2000)
advance(60)
assert(#logs==7 and calls==2 and requests==9,"no stale timeout, retries or extra chat")
print("Passed scan button percentages, chat milestones, duplicate events, errors and recovery.")
