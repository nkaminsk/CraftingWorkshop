-- A live Forever auction scan returned 64 pages of 500. Never infer a
-- total from the first few replies or leave progress stuck at a ceiling.
local W=dofile("tests/client.lua")
local api,logs=C_AuctionHouse,{}
local all,complete
W.note=function(line) logs[#logs+1]=line end
api.SendBrowseQuery=function() all,complete={},false end
api.RequestMoreBrowseResults=function() end
api.GetBrowseResults=function() return all end
api.HasFullBrowseResults=function() return complete end
send("AUCTION_HOUSE_SHOW")
local button=find("Workshop Scan","Button")
local function page(i,last)
    local added={}
    for n=1,500 do
        local row={itemKey={itemID=13457},totalQuantity=2,minPrice=900}
        added[n],all[#all+1]=row,row
    end
    complete=i==last
    if i==1 then send("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    else send("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",added) end
    assert(not button.text:find("100%%"))
    advance(1)
end
local function countOnly(n)
    assert(button.text:find(tostring(n)) and not button.text:find("%%"),button.text)
    local status=W.scanStatus()
    assert(status:find(n.." results",1,true) and not status:find("%%"),status)
end
button:click()
for i=1,63 do
    page(i)
    countOnly(i*500)
end
assert(#logs>=3 and #logs<=9)
for _,log in ipairs(logs) do assert(not log:find("%%"),log) end
page(64,64)
assert(W.market.browseRows==32000 and button.text=="Workshop 100%")
advance(2)
button.scripts.OnUpdate(button,2)
logs={}
button:click()
local checkpoints={[1]=1,[9]=14,[16]=25,[32]=50,[48]=75,[60]=93,[63]=98}
for i=1,63 do
    page(i)
    if checkpoints[i] then assert(button.text:find("~"..checkpoints[i].."%",1,true),button.text) end
end
for i,n in ipairs({8000,16000,24000}) do
    assert(logs[i+1]:find((i*25).."%",1,true) and logs[i+1]:find(tostring(n)),logs[i+1])
end
page(64)
countOnly(32000)
page(65)
countOnly(32500)
send("AUCTION_HOUSE_BROWSE_FAILURE")
assert(W.market.browseRows==32000 and W.market.prices[13457]==900)
print("Verified first scan, 32,000-result baseline, growing market and failed-scan recovery.")
