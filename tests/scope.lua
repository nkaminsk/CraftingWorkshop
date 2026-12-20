-- Exercise a clean install through public gestures, including scans before
-- the Workshop window has ever been built. Run with lua tests/scope.lua ./
local W=dofile("tests/client.lua")
local command=SlashCmdList.CRAFTINGWORKSHOP
local checks=0
local function equal(a,b,why)
    assert(a==b,why.." (got "..tostring(a)..", wanted "..tostring(b)..")")
    checks=checks+1
end
local function visible(text) return (pcall(find,text,"Button")) end
local function hiddenActions()
    for _,text in ipairs({"Workshop Scan","Refresh recipe","Search in AH","Alliance 5%","Blackwater 15%"}) do
        equal(visible(text),false,"no remote button "..text)
    end
end
local function clean()
    for _,key in ipairs({"runs","sales","invoices","auctionFilter","restock"}) do
        equal(W.db[key],nil,"no "..key.." storage")
    end
    for _,key in ipairs({"overrides","watch"}) do
        equal(W.market[key],nil,"no market "..key.." storage")
    end
end
local ah=C_AuctionHouse
local queries=0
ah.ReplicateItems=function() queries=queries+1 end
local native=AuctionHouseFrame
clean()
equal(W.frame,nil,"initially lazy")
command("scan")
W.scan()
equal(queries,0,"no offsite scan")
equal(W.openAuction,nil,"no search handoff")
hiddenActions()

-- Blizzard can finish loading its UI after the interaction begins.
AuctionHouseFrame=nil
send("AUCTION_HOUSE_SHOW")
AuctionHouseFrame=native
send("ADDON_LOADED","Blizzard_AuctionHouseUI")
advance(.25)
equal(#native.children,1,"one shortcut set after deferred attachment")
local scan=find("Workshop Scan","Button")
equal(scan.parent,native,"scan shortcut belongs to the game window")
auctionRows={{13457,1,32000},{7068,5,80000},{13463,10,40000}}
scan:click()
equal(queries,1,"one native request")
equal(W.frame,nil,"shortcut works on its own")
equal(scan.enabled,false,"no concurrent full scan")
send("REPLICATE_ITEM_LIST_UPDATE")
equal(W.price(13463),4000,"quote loaded")
send("REPLICATE_ITEM_LIST_UPDATE")
equal(W.itemHistory(13463).count,1,"duplicate event keeps a single observation")
equal(scan.text,"Workshop 100%","short confirmation on completion")
advance(2)
scan.scripts.OnUpdate(scan,1)
equal(scan.text,"Workshop 14:58","legacy replication cooldown after confirmation")
command("")
equal(W.frame:IsVisible(),true,"workshop opens")
equal(W.frame.scan,nil,"no duplicate scan button")
equal(W.frame.house,nil,"no manual house picker")
equal(#W.frame.Tabs,3,"three linked views")
equal(CraftingWorkshopFrameTab1.text,"Opportunities","opportunities first")
equal(CraftingWorkshopFrameTab2.text,"Crafting Plan","plan second")
equal(CraftingWorkshopFrameTab3.text,"Gathering","gathering third")
equal(CraftingWorkshopFrameTab4,nil,"no fourth tab")
W.setTab(4)
equal(W.frame.selectedTab,1,"unknown tab ignored")
equal(visible("Refresh recipe"),false,"no recipe check")
send("AUCTION_HOUSE_CLOSED")
hiddenActions()
equal(scan:IsVisible(),false,"hide dock cooldown")
equal(visible("Workshop 15:00"),false,"no frame cooldown")
equal(W.frame.cached:GetText():find("Saved prices",1,true)~=nil,true,"cached prices labeled")
command("Greater Fire Protection Potion")
IsShiftKeyDown=function() return true end
materialButton(7068):click()
equal(W.frame:IsShown(),true,"offsite shift click stays local")
equal(find("Gathering saves  16000c each","label"):IsVisible(),true,"material savings")
equal(find("ROI  48.3%","label"):IsVisible(),true,"per-item ROI shown")
IsShiftKeyDown=function() return false end
send("TRADE_SKILL_SHOW")
advance(.4)
find("Add to plan","Button"):click()
command("plan")
equal(W.db.plan[17574],1,"queued one")
hiddenActions()
bags[13463],bags[7068],bags[8925]=1,1,1
send("BAG_UPDATE_DELAYED")
advance(.4)
equal(materialButton(7068).count:GetText(),"0","filled shopping row stays with zero needed")
equal(materialButton(7068).price:GetText(),W.money(16000),"filled row retains unit price")
equal(W.evaluate(W.byID[17574]).profit,9900,"gathered items retain replacement value")
send("MAIL_SHOW")
send("MAIL_INBOX_UPDATE")
send("ZONE_CHANGED_NEW_AREA")
advance(10)
clean()

-- Reopening the auction window must not add controls to the plan.
send("AUCTION_HOUSE_SHOW")
equal(#native.children,1,"no duplicate shortcuts")
equal(visible("Search in AH"),false,"no selection on filled plan")
equal(visible("Refresh recipe"),false,"no recipe refresh on plan")
equal(visible("Alliance 5%"),false,"no Auction House price controls")
equal(W.price(13463),4000,"opening a market leaves cached data alone")
advance(901)
scan.scripts.OnUpdate(scan,1)
equal(scan.enabled,true,"cooldown ends on native frame")
command("scan")
equal(queries,1,"command directs to native button")
scan:click()
equal(queries,2,"one click starts next scan")
send("AUCTION_HOUSE_CLOSED")
send("REPLICATE_ITEM_LIST_UPDATE")
equal(W.busy(),false,"no scan survives close")
equal(W.price(13463),4000,"late event cannot change prices")
hiddenActions()
advance(86400)
W.frame.scripts.OnUpdate(W.frame,1)
equal(W.price(13463),4000,"keep last scan offsite")
advance(13*86400)
W.frame.scripts.OnUpdate(W.frame,1)
equal(W.price(13463),nil,"offsite expiry")
equal(W.frame.cached.text:find("/cwork scan",1,true)~=nil,true,"compact next step next to the tracker button")
W.setTab(1)
equal(W.frame.cached.text:find("Use Workshop Scan at an auctioneer",1,true)~=nil,true,"next step after expiry")
equal(W.db.plan[17574],1,"plan survives scan expiry")
clean()

-- Old targets may still be in a character's saves. Leave them untouched
-- and never let their quantities affect a manually chosen plan.
local old={[17574]={target=100,minimum=42},[7837]={target=7}}
W.db.restock=old
W.init()
send("PLAYER_LOGIN")
send("BAG_UPDATE_DELAYED")
advance(.6)
command("Greater Fire Protection Potion")
equal(visible("Set target"),false,"no recipe target editor")
command("plan")
equal(visible("Stock targets"),false,"no target manager")
for _,word in ipairs({"targets","restock"}) do
    command(word)
    equal(W.frame.selectedTab,1,"former command is an ordinary search")
    equal(find(word,"EditBox"):IsVisible(),true,"search for "..word)
    equal(visible("Save target"),false,"no obsolete shortcut")
end
local messages,previous={},W.note
W.note=function(text) messages[#messages+1]=text end
command("help")
W.note=previous
local help=table.concat(messages," ")
equal(help:find("/cwork targets",1,true),nil,"retired targets shortcut")
equal(help:find("/cwork restock",1,true),nil,"retired restock shortcut")
equal(W.db.restock,old,"prior saves remain intact")
equal(old[17574].target,100,"no target migration")
equal(old[17574].minimum,42,"no legacy field cleanup")
equal(W.db.plan[17574],1,"existing manual quantity survives")
equal(W.db.plan[7837],nil,"no extra crafts from retired settings")
print("Passed "..checks.." shortcut, cache and feature removal assertions.")
