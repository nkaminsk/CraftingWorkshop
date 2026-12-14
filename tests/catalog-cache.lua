-- All professions is the most expensive list when a price provider is loaded.
local W=dofile("tests/client.lua")
local calls,reads=0,0
Auctionator={API={v1={GetAuctionPriceByItemID=function() calls=calls+1 return 500 end}}}
GetProfessions=function() end
GetProfessionInfo=function() end
GetServerTime=function() reads=reads+1 return clock end
send("ADDON_LOADED","Auctionator")
W.show()
assert(W.db.job=="All professions" and calls>1000)
assert(reads<100,"one server time read per recipe")
W.frame:Hide()
calls,reads=0,0
W.db.filter="Profitable"
W.show()
W.refresh()
assert(calls==0 and reads<100,"quick reopen or filter rebuilt provider data")
W.frame:Hide()
advance(61)
W.show()
assert(calls>1000,"later reopen must retry external prices")
calls=0
W.saveBrowseSnapshot({[13463]=111},1)
W.refresh()
assert(W.price(13463)==111 and not W.price(13457) and calls==0)
advance(86400)
assert(W.price(13463)==500 and calls==1)
print("Verified catalog cache across reopen, profit filters, provider retry and native scan expiry.")
