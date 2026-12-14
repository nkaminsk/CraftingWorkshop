local W=dofile("tests/client.lua")
local fish,oil=6359,6371
assert(W.itemHistory and not W.itemHistory(fish),"history must start empty")
local start=clock
local calendar={year=2026,month=12,monthDay=13,hour=23,minute=59}
C_DateAndTime={GetCurrentCalendarTime=function() return calendar end}
W.saveSnapshot({[fish]=100/3},{[fish]={100/3,3}},1,nil,true)
W.saveBrowseSnapshot({[fish]=120},1)
local h=W.itemHistory(fish)
assert(h.count==2 and h.points[1].price==100/3 and h.points[2].stamp==start)
assert(h.median==(100/3+120)/2 and h.points[1].when=="Sun Dec 13 23:59")
assert(W.itemHistory(fish)==h,"reuse a stationary hover")
W.saveBrowsePage("Alliance",{[fish]=170})
assert(W.price(fish)==170 and W.itemHistory(fish).points[2].price==120)
advance(32)
calendar={year=2026,month=12,monthDay=14,hour=0,minute=0}
W.saveBrowseSnapshot({[fish]=120},1)
W.saveBrowseSnapshot({[oil]=300},1)
h=W.itemHistory(fish)
assert(#h.points==4 and not h.points[4].price and h.count==3 and h.median==120)
assert(h.high.price==120 and h.low.price==100/3 and h.points[3].when=="Mon Dec 14 00:00")
assert(not W.price(fish) and not W.itemHistory(359),"avoid suffix matches or filling current quotes")
W.saveCheck(fish,{5,1})
assert(W.price(fish)==5 and W.itemHistory(fish).count==3)
W.init()
assert(W.itemHistory(fish).median==120 and W.itemHistory(oil).count==1)
W.db.neutral=true
W.useMarket()
assert(not W.itemHistory(fish))
C_DateAndTime=nil
W.saveBrowseSnapshot({[fish]=99000001},1)
assert(W.itemHistory(fish).points[1].when:find("local") and W.itemHistory(fish).median==99000001)
W.db.neutral=false
W.useMarket()
assert(W.itemHistory(fish).count==3)
advance(14*86400-32)
assert(W.itemHistory(fish).count==1,"expire cached observations at exactly 14 days")
assert(not W.price(fish),"history never replaces an expired price")
W.saveBrowseSnapshot({[fish]=101},1)
assert(W.itemHistory(fish).median==110.5)
advance(32)
W.market.history[1]=false
W.market.history[2]={stamp=clock+1}
W.db.markets.Horde={history="old"}
W.init()
assert(W.itemHistory(fish).median==101 and #W.market.history==1)
assert(not W.db.markets.Blackwater.history and not W.db.markets.Horde.history)
W.market.history[1].prices=";6359:bad;"
W.init()
assert(not W.itemHistory(fish) and W.price(fish)==101)
print("Verified exact per-scan history, realm dates, gaps, expiry, isolation and reloads.")
