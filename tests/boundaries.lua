-- Verify ownership of actions across Workshop, the native client and optional integrations.
local W=dofile("tests/client.lua")
local checks=0
local function eq(actual,expected,why)
    assert(actual==expected,why.." (got "..tostring(actual)..", expected "..tostring(expected)..")")
    checks=checks+1
end
local command=SlashCmdList.CRAFTINGWORKSHOP
local function click(label) find(label,"Button"):click() end
local function visible(label) return (pcall(find,label,"Button")) end
local api=C_AuctionHouse
local native=AuctionHouseFrame
local skill=C_TradeSkillUI
local herb,fire,vial=13463,7068,8925
local potion=W.byID[17574]
local frost=W.byID[17575]
local function forbidden() error("Workshop tried to perform a player action") end
for _,name in ipairs({"PlaceBid","PostItem","PostCommodity","CancelAuction","ConfirmPostItem",
    "ConfirmPostCommodity","StartCommoditiesPurchase","ConfirmCommoditiesPurchase","CloseAuctionHouse"}) do
    api[name]=forbidden
end
skill.SetRecipeTracked,skill.CraftRecipe,skill.CraftEnchant=forbidden,forbidden,forbidden
BuyMerchantItem=forbidden
local scans,nativeHides,unwanted=0,0,0
local function extra()
    unwanted=unwanted+1
    error("Only full scans are permitted")
end
api.ReplicateItems=function() scans=scans+1 end
api.SendSearchQuery,api.SendBrowseQuery,api.SendSellSearchQuery=extra,extra,extra
native.SearchBar={SetSearchText=extra,StartSearch=extra,text="Player search"}
native:SetScript("OnHide",function() nativeHides=nativeHides+1 end)
Enum={PlayerInteractionType={Auctioneer=21,Merchant=5}}
local interacting=false
C_PlayerInteractionManager={IsInteractingWithNpcOfType=function(kind)
    assert(kind==21)
    return interacting
end}
command("Greater Fire Protection Potion")
W.saveCheck(herb,{4000,6})
W.saveCheck(potion.item,{32000,5})
ProfessionsFrame:Hide()
native:Hide()
send("AUCTION_HOUSE_SHOW")
W.scan()
eq(scans,0,"hidden game window blocks all live calls")
native:Show()
W.scan()
eq(scans,0,"window alone cannot start a scan")
interacting=true
send("PLAYER_INTERACTION_MANAGER_FRAME_SHOW",21)
eq(visible("Workshop Scan"),true,"auctioneer ready")
send("PLAYER_INTERACTION_MANAGER_FRAME_HIDE",5)
eq(visible("Workshop Scan"),true,"ignore different interaction")
eq(#native.children,1,"only the scan shortcut")
eq(scans,0,"visiting an auctioneer performs no scan")
for _,label in ipairs({"Workshop","Search in AH","Refresh item","Refresh recipe","Alliance 5%","Blackwater 15%"}) do
    eq(visible(label),false,"no extra live control "..label)
end
IsShiftKeyDown=function() return true end
materialButton(herb):click()
find(potion.name,"label").parent:click()
IsShiftKeyDown=function() return false end
eq(unwanted,0,"no search API used")
eq(native.SearchBar.text,"Player search","preserve native search")
eq(W.frame:IsVisible(),true,"no redirection")
local function readyButton()
    advance(901)
    local btn=native.children[1]
    btn.scripts.OnUpdate(btn,1)
    return btn
end
auctionRows={}
for i=1,1100 do auctionRows[i]={herb,3,300} end
click("Workshop Scan")
eq(scans,1,"one explicit request")
send("REPLICATE_ITEM_LIST_UPDATE")
eq(W.busy(),true,"scan in progress")
interacting=false
advance(.2)
eq(W.busy(),false,"lost interaction cancels scan")
eq(W.price(herb),4000,"partial data discarded")
interacting=true
send("AUCTION_HOUSE_SHOW")
readyButton():click()
eq(scans,2,"another native click")
native:Hide()
eq(nativeHides,2,"Blizzard's original script still runs")
eq(W.busy(),false,"hide stops scan even before close event")
send("REPLICATE_ITEM_LIST_UPDATE")
eq(W.price(herb),4000,"late replication ignored")
native:Show()
advance(901)
W.scan()
eq(scans,2,"show alone cannot revive closed auction")
send("PLAYER_INTERACTION_MANAGER_FRAME_SHOW",21)
send("PLAYER_INTERACTION_MANAGER_FRAME_HIDE",21)
eq(visible("Workshop Scan"),false,"interaction close")
for _,event in ipairs({"AUCTION_HOUSE_DISABLED","PLAYER_LEAVING_WORLD"}) do
    send("AUCTION_HOUSE_SHOW")
    send(event)
    W.scan()
    eq(scans,2,"no request following "..event)
end

-- Rejected requests cannot consume cooldown or replace prices.
send("AUCTION_HOUSE_SHOW")
local replicate=api.ReplicateItems
local previous=CraftingWorkshopScanDB.lastScan
api.ReplicateItems=function() return false end
readyButton():click()
eq(W.busy(),false,"server rejected read")
eq(CraftingWorkshopScanDB.lastScan,previous,"rejected read preserves last request time")
api.ReplicateItems=nil
eq(readyButton().enabled,false,"missing API disables the button")
W.scan()
eq(W.busy(),false,"unsupported full scan")
eq(W.price(herb),4000,"missing API keeps prices")
api.ReplicateItems=replicate
send("AUCTION_HOUSE_CLOSED")

-- An open request and an accepted native recipe are different events.
command("Greater Fire Protection Potion")
send("TRADE_SKILL_SHOW")
advance(.3)
click("Profession")
eq(opened,17574,"expected native recipe")
eq(W.frame:IsVisible(),true,"wait for acknowledgement")
send("OPEN_RECIPE_RESPONSE",17575)
eq(W.frame:IsVisible(),true,"unrelated response ignored")
send("OPEN_RECIPE_RESPONSE",17574)
eq(W.frame:IsVisible(),false,"matching response hands off")
command("Greater Fire Protection Potion")
click("Profession")
advance(4.1)
send("OPEN_RECIPE_RESPONSE",17574)
eq(W.frame:IsVisible(),true,"late response ignored")
click("Profession")
CraftingWorkshopFrameTab2:click()
send("OPEN_RECIPE_RESPONSE",17574)
eq(W.frame:IsVisible(),true,"never close a new tab")
command("Greater Fire Protection Potion")
click("Profession")
command("Fire Oil")
send("OPEN_RECIPE_RESPONSE",17574)
eq(W.frame:IsVisible(),true,"never close another recipe")
ProfessionsFrame_LoadUI=function() return false end
opened=nil
click("Profession")
eq(opened,nil,"load failure stops open request")
eq(W.frame:IsVisible(),true,"fallback preserves Workshop")
ProfessionsFrame_LoadUI=nil
skill.OpenRecipe=function(id) send("OPEN_RECIPE_RESPONSE",id) end
click("Profession")
eq(W.frame:IsShown(),false,"synchronous response also works")

local get=skill.GetRecipeInfo
skill.GetRecipeInfo=function(id) return {recipeID=id+1,learned=false} end
eq(W.scanProfession(),"loading","crossed profession response ignored")
eq(W.status(potion),"Learned","retain last good knowledge")
skill.GetRecipeInfo=get
local yield=2
skill.GetRecipeSchematic=function(id)
    return sampleSchematic(id,yield)
end
W.scanProfession()
eq(W.yield(potion),2,"native fixed output")
yield=1
W.scanProfession()
eq(W.yield(potion),1,"correct outdated fixed output")
local reads=0
skill.GetRecipeSchematic=function(id)
    reads=reads+1
    return sampleSchematic(id,yield)
end
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
advance(.4)
eq(reads,2,"read each learned schematic once")
send("TRADE_SKILL_LIST_UPDATE")
advance(.4)
eq(reads,2,"routine list changes reuse fixed yields")
send("TRADE_SKILL_CLOSE")
send("TRADE_SKILL_SHOW")
advance(.4)
eq(reads,4,"reopening rechecks recipe quantities")
command("Greater Frost Protection Potion")
find(W.source(frost),"label").parent:click()
eq(find(W.itemName(frost.scroll),"label"):IsVisible(),true,"show missing scroll")
send("NEW_RECIPE_LEARNED",frost.id)
eq(pcall(find,W.itemName(frost.scroll),"label"),false,"retire scroll once learned")
send("TRADE_SKILL_CLOSE")

-- Unlearning a profession closes its window, so there may never be another scan.
W.db.known[2963]=true
W.saveCheck(2589,{11,100})
W.saveCheck(2996,{900,100})
eq(W.cost(2996).price,22,"known bolt recipe is a cheaper intermediate")
command("Bolt of Linen Cloth")
click("Add to plan")
local spellReads=0
C_SpellBook={IsSpellKnown=function(id)
    if id==2963 then spellReads=spellReads+1 return false end
    return true
end}
send("SKILL_LINES_CHANGED")
send("SKILL_LINES_CHANGED")
advance(1)
eq(spellReads,1,"coalesce skill changes")
eq(W.db.known[2963],nil,"drop stale recipe without reopening the profession")
eq(W.status(potion),"Learned","retain other professions")
eq(visible("Add to plan"),false,"remove the forgotten profession from search results")
eq(W.db.plan[2963],1,"preserve queued work")
eq(W.cost(2996).price,900,"stop quoting the forgotten intermediate")
W.db.known[2963]=true
C_SpellBook.IsSpellKnown=function(id)
    if id==2963 then return false end
    if id==potion.id then error("unavailable spell data") end
    return nil
end
send("PLAYER_LOGIN")
advance(1)
eq(W.db.known[2963],nil,"repair stale saved knowledge on login")
eq(W.status(potion),"Learned","preserve knowledge on spell lookup error")
eq(W.status(frost),"Learned","preserve knowledge when spell lookup is inconclusive")
C_SpellBook=nil

-- A vendor hint can remain useful even when its inventory cannot be priced.
local merchant={price=1500,stackCount=5,numAvailable=-1,isPurchasable=true}
C_MerchantFrame.GetItemInfo=function() return merchant end
W.saveCheck(vial,{800,10})
W.scanVendor()
eq(W.cost(vial).price,300,"unlimited unit price")
merchant.isPurchasable=false
W.scanVendor()
eq(W.vendorPrice(vial),nil,"unavailable shop invalidates old price")
eq(W.cost(vial).price,800,"prefer usable buyouts")
local alternatives=W.findSources(potion,vial)
local unavailable
for _,row in ipairs(alternatives) do
    if row.observed and row.seller==UnitName("npc") then unavailable=row end
end
eq(unavailable and unavailable.detail:find("Unavailable",1,true)~=nil,true,"explain vendor restriction")
eq(alternatives[1].condition,nil,"show a usable alternative before the unavailable shop")
merchant.isPurchasable=true
merchant.numAvailable=2
W.scanVendor()
eq(W.vendorPrice(vial),nil,"limited offer cannot fall through to base vendor price")
merchant.numAvailable=0
W.scanVendor()
eq(W.cost(vial).origin,"Item check","out of stock")
merchant.numAvailable=-1
merchant.hasExtendedCost=true
W.scanVendor()
eq(W.vendorPrice(vial),nil,"extended cost cannot be priced in copper alone")
merchant.hasExtendedCost=false
merchant.price=2000
W.scanVendor()
eq(W.vendorPrice(vial),400,"stock recovery")
eq(W.db.shops[vial].restriction,nil,"restrictions clear")
local mapped
C_Map.SetUserWaypoint=function() return false end
C_Map.OpenWorldMap=function(map) mapped=map end
W.pin({map=1447,title="Azshara",points={.2,.35}})
eq(mapped,1447,"game map fallback when waypoint fails")
W.pin({map=1448,title="Felwood"})
eq(mapped,1448,"show zone with no coordinates")
print("Passed "..checks.." native client boundary assertions.")
