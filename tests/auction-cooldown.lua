-- The cooldown protects the account even if a response never arrives.
local calls=0
function hooksecurefunc(api,key,after)
    local orig=api[key]
    api[key]=function(...)
        calls=calls+1
        orig(...)
        after(...)
    end
end
CraftingWorkshopDB={requested=1780000000-120}
local W=dofile("tests/client.lua")
local api,herb=C_AuctionHouse,13463
local response="REPLICATE_ITEM_LIST_UPDATE"
local checks=0
local function eq(got,want,why)
    assert(got==want,why.." (got "..tostring(got)..", expected "..tostring(want)..")")
    checks=checks+1
end
local note
W.note=function(message) note=message end
local function status(text)
    SlashCmdList.CRAFTINGWORKSHOP("scan")
    eq(note:find(text,1,true)~=nil,true,"scan status includes "..text)
end
local function open() send("AUCTION_HOUSE_SHOW") end
local function close() send("AUCTION_HOUSE_CLOSED") end
eq(W.fullCooldown(),780,"honor a recent legacy request")
CraftingWorkshopDB=nil
W.init()
eq(W.fullCooldown(),780,"legacy request follows the account")
advance(780)
W.saveCheck(herb,{4200,1})
local house="Alliance"
function UnitFactionGroup(unit) return unit=="npc" and house or "Alliance" end
open()
local b=AuctionHouseFrame.children[1]
local ready=api.IsThrottledMessageSystemReady
api.IsThrottledMessageSystemReady=function() error("unavailable") end
b:click()
eq(calls,0,"recheck a stale enabled button without propagating errors")
eq(W.fullCooldown(),0,"readiness failure is local")
api.IsThrottledMessageSystemReady=ready
local request=api.ReplicateItems
auctionRows={{herb,1,33}}
api.ReplicateItems=function() send(response) error("unavailable") end
W.scan()
eq(W.busy(),false,"request exception releases scanner")
eq(W.price(herb),4200,"an early event followed by an exception is ignored")
eq(W.fullCooldown(),0,"failed call does not start a cooldown")
api.ReplicateItems=request
W.scan()
W.scan()
eq(calls,1,"one request while pending")
eq(W.fullCooldown(),900,"immediate reservation")
status("Waiting")
close()
house="Neutral"
for i=1,4 do open() W.scan() close() end
open()
eq(calls,1,"cannot bypass cooldown by reopening at another auctioneer")
send(response)
eq(W.marketKey(),"Alliance","a late reply cannot change markets")
eq(W.price(herb),4200,"a late reply cannot overwrite prices")
status("15:00")
close()
CraftingWorkshopDB=nil
W.init()
open()
advance(899)
W.scan()
eq(calls,1,"switching characters does not reset the cooldown")
status("0:01")
advance(1)
W.scan()
eq(calls,2,"one new request at the 15-minute boundary")
send("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
send("AUCTION_HOUSE_SHOW_ERROR",7)
eq(W.busy(),true,"an unrelated message cannot settle an unkeyed request")
advance(46)
eq(W.busy(),false,"timeout ends the wait")
eq(W.fullCooldown(),854,"an unanswered scan still counts")
status("timed out")
status("14:14")
W.scan()
send(response)
eq(W.market.stamp,nil,"ignore replies after timeout")
eq(calls,2,"no automatic or manual retry during cooldown")
advance(854)
local present=false
function UnitExists(unit) return unit~="npc" or present end
api.ReplicateItems()
advance(.1)
present=true
send(response)
W.scan()
eq(calls,3,"observed scan at an unidentified auctioneer still reserves the window")
eq(W.market.stamp,nil,"never publish a scan with an unknown market")
close()
advance(901)
Enum={PlayerInteractionType={Auctioneer=21}}
C_PlayerInteractionManager={IsInteractingWithNpcOfType=function() return true end}
AuctionHouseFrame:Hide()
open()
api.ReplicateItems()
advance(.1)
AuctionHouseFrame:Show()
W.scan()
send(response)
eq(calls,4,"a delayed native window cannot hide a confirmed request")
eq(W.market.stamp,nil,"a delayed native window does not revive an unpaired reply")
advance(901)
local serverTime=GetServerTime
GetServerTime=function() return math.floor(GetTime()) end
advance(math.ceil(clock)-clock+.95)
W.scan()
close()
open()
advance(899.1)
W.scan()
eq(calls,5,"whole-second server clock cannot release a scan early")
advance(.91)
W.scan()
eq(calls,6,"a full elapsed cooldown permits another request")
close()
GetServerTime=serverTime
advance(901)
CraftingWorkshopScanDB.lastScan=clock+1
eq(W.fullCooldown(),900,"minor backwards clock correction cannot unlock a request")
CraftingWorkshopScanDB.lastScan=clock+86400
eq(W.fullCooldown(),0,"ignore corrupt dates")
print("Passed "..checks.." auction cooldown and error assertions.")
