-- Simulate the item post-call with the usual bag and slot arguments.
local post,slot
Enum={TooltipDataType={Item=0}}
TooltipDataProcessor={AddTooltipPostCall=function(kind,callback)
    assert(kind==0 and not post)
    post=callback
end}
NUM_TOTAL_EQUIPPED_BAG_SLOTS=5
C_Container={GetContainerItemInfo=function(bag,index)
    assert(bag>=0 and bag<=5 and index==3)
    return slot
end}
local W=dofile("tests/client.lua")
assert(post,"missing bag price hook")
C_AuctionHouse.SendBrowseQuery=function() error("bag hover queried the auction house") end
C_AuctionHouse.ReplicateItems=C_AuctionHouse.SendBrowseQuery
local secret={}
function issecretvalue(v) return v==secret end
local tip=GameTooltip
tip.IsForbidden=function() return false end
local info={getterName="GetBagItem",getterArgs={0,3}}
local herb,vial,potion=13463,3371,13457
local lines={}
local function font(text) return {GetText=function() return text end} end
function tip:NumLines() return #lines end
function tip:AddDoubleLine(label,amount)
    lines[#lines+1]={label,amount}
    _G["GameTooltipTextLeft"..#lines]=font(label)
    _G["GameTooltipTextRight"..#lines]=font(amount)
end
local function clear()
    lines={}
    tip.info,tip.processingInfo=nil,info
end
local function hover(id,count)
    clear()
    slot={itemID=id,stackCount=count}
    post(tip,{id=id})
end
hover(herb,20)
assert(#lines==0,"no scan")
W.saveSnapshot({[herb]=22.5,[potion]=999,[vial]=33330099},{},3)
hover(herb,20)
assert(not W.frame and #lines==2 and lines[1][1]:find("each") and lines[1][2]==W.money(22.5))
assert(lines[2][1]:find("20") and lines[2][2]==W.money(450),"multiply before rounding")
post(tip,{id=herb})
assert(#lines==2,"duplicate callback")
hover(vial,1)
assert(#lines==1 and lines[1][2]==W.money(33330099),"large auction ask, not vendor cost")
hover(potion,1)
assert(#lines==0,"finished item with no reagent uses")
info.getterArgs[1]=5
W.saveBrowseSnapshot({[herb]=700},1)
hover(herb,3)
assert(#lines==2 and lines[1][1]:find("est") and lines[2][2]==W.money(2100))
clear()
tip.info,tip.processingInfo=info,nil
post(tip,{})
assert(#lines==2,"bag slot can identify item while tooltip data loads")

-- Other tooltip contexts, empty or recycled slots and secret values.
clear()
post(UIParent,{id=herb})
for _,getter in ipairs({"GetItemByID","GetHyperlink","GetInventoryItem"}) do
    tip.processingInfo={getterName=getter,getterArgs={0,3}}
    post(tip,{id=herb})
end
tip.processingInfo=info
for _,bag in ipairs({-1,6,secret}) do
    info.getterArgs[1]=bag
    post(tip,{id=herb})
end
info.getterArgs[1]=0
info.excludeLines=true
post(tip,{id=herb})
info.excludeLines=nil
tip.IsForbidden=function() return true end
post(tip,{id=herb})
tip.IsForbidden=function() return false end
post(tip,{id=vial})
post(tip,secret)
post(tip,{id=secret})
slot=secret
post(tip,{id=herb})
slot=nil
post(tip,{id=herb})
assert(#lines==0,"non-bag, empty, restricted or mismatched slots")
hover(secret,1)
assert(#lines==0)
hover(herb,secret)
assert(#lines==0,"unsafe tooltip data")
hover(herb,1)
assert(#lines==1)
for _,label in ipairs({"Auction x1 (scan)","Auction","Auction|cff99ccff x5|r",
                       "Auction x5","Auction|cnLIGHTBLUE_FONT_COLOR: x5|r"}) do
    clear()
    tip:AddDoubleLine(label,"7s")
    post(tip,{id=herb})
    assert(#lines==1,"overlapping addon "..label)
end
clear()
tip:AddDoubleLine("Auction","|cffffffffUnknown  |r")
tip:AddDoubleLine("Craft cost (est.)","8s")
tip:AddDoubleLine(secret,secret)
post(tip,{id=herb})
assert(#lines==4,"unrelated or empty estimates must not hide the quote")
SlashCmdList.CRAFTINGWORKSHOP("bagprices off")
hover(herb,1)
assert(#lines==0)
SlashCmdList.CRAFTINGWORKSHOP("bagprices on")

local calls=0
Auctionator={API={v1={GetAuctionPriceByItemID=function()
    calls=calls+1
    return 500
end}}}
W.saveSnapshot({},{},0)
hover(herb,1)
assert(#lines==0 and calls==0,"fresh empty scan takes priority")
W.show("Alchemy")
advance(86400)
hover(herb,2)
assert(#lines==2 and lines[1][1]:find("Auctionator") and lines[2][2]==W.money(1000))
hover(herb,2)
assert(calls==1,"repeated hover must use cached quotes")
local refreshes=0
local refresh=W.refresh
W.refresh=function() refreshes=refreshes+1 refresh() end
W.frame:GetScript("OnUpdate")(W.frame,.5)
W.frame:GetScript("OnUpdate")(W.frame,.5)
assert(refreshes==1,"hover expiry should refresh open Workshop once")
W.db.neutral=true
W.useMarket()
hover(herb,2)
assert(#lines==0,"no faction fallback on neutral market")
W.saveSnapshot({[herb]=123},{},1)
hover(herb,2)
assert(lines[1][1]:find("Blackwater") and lines[2][2]==W.money(246))
advance(86400)
hover(herb,2)
assert(#lines==2 and lines[1][1]:find("|cffffbf66",1,true) and lines[2][2]==W.money(246),
    "mark the saved Blackwater price and keep its stack total")
advance(13*86400)
hover(herb,2)
assert(#lines==0,"no expired prices")
W.db.neutral=false
Auctionator=nil
W.useMarket()
hover(herb,4)
assert(#lines==0,"no tooltip prices from an expired scan without Auctionator")
print("Verified bag-only reagent tooltips, stacks, overlays, market selection, cache and expiry.")
