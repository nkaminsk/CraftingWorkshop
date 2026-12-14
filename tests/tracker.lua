-- Exercise the real plan, event handlers and tracker on Lua 5.1.
local W = dofile("tests/client.lua")
local checks=0
local function eq(got,want,why)
    assert(got==want,why.." (got "..tostring(got)..", wanted "..tostring(want)..")")
    checks=checks+1
end
local function click(label) find(label,"Button"):click() end
local function visible(text,kind) return (pcall(find,text,kind or "Button")) end
local command=SlashCmdList.CRAFTINGWORKSHOP
local herb,fire,vial=13463,7068,8925
local bank,bankReads,bad={},0,nil
local function inventory(id,withBank,charges,reagents,account)
    local count=bags[id] or 0
    assert(not charges and not account,"no charges or account bank")
    if not withBank then assert(not reagents) return count end
    bankReads=bankReads+1
    assert(reagents,"personal reagent storage")
    if bad=="error" then error("bank unavailable") end
    if bad=="nil" then return nil end
    if bad=="small" then return count-1 end
    if bad=="secret" then return 123456 end
    return count+(bank[id] or 0)
end
C_Item.GetItemCount=inventory
local function stockChange(event)
    send(event or "BAG_UPDATE_DELAYED")
    advance(.3)
end
local function byID(rows,id)
    for _,row in ipairs(rows) do if row.item==id then return row end end
end
local function target(id)
    local _,_,_,_,list=W.plan()
    return byID(list,id)
end
local function itemRow(id)
    for _,row in ipairs(W.trackerFrame.rows) do
        if row:IsVisible() and row.entry.item==id then return row end
    end
end
local function managerRow(id)
    local function search(widget)
        if not widget:IsVisible() then return end
        if widget.toggle and widget.entry and widget.entry.item==id then return widget end
        for _,child in ipairs(widget.children) do
            local match=search(child)
            if match then return match end
        end
    end
    return assert(search(W.frame),"missing row "..W.itemName(id))
end

eq(W.trackerFrame,nil,"tracker is opt-in")
eq(W.frame,nil,"tracker does not open Workshop")
stockChange()
eq(bankReads,0,"idle when disabled")
W.db.known[17574]=true
W.saveCheck(herb,{4000,8,4200,16})
W.saveCheck(fire,{16000,3,16500,6})
W.saveCheck(13457,{32000,3})
bags[herb],bags[fire],bags[vial]=2,1,5
bank[herb],bank[fire],bank[vial]=1,4,2
W.db.plan={[17574]=5}
local _,buy,_,est,goals=W.plan(true)
eq(#goals,3,"complete and incomplete materials listed")
eq(#buy,1,"only buy the shortage")
eq(buy[1].item,herb,"missing herb")
eq(buy[1].count,2,"bank-inclusive result counts bags once")
eq(byID(goals,herb).have,3,"total held")
eq(byID(goals,herb).bank,1,"separate personal bank")
eq(byID(goals,herb).withdraw,1,"partial bank fulfillment")
eq(byID(goals,fire).withdraw,4,"full bank fulfillment")
eq(byID(goals,vial).withdraw,0,"surplus requires no withdrawal")
eq(byID(goals,vial).used,5,"reserved quantity stops at goal")
eq(est[17574].profit,9700,"profit still uses full replacement")
eq(W.evaluate(W.byID[17574]).profit,9900,"single craft price unaffected")
bags[herb]=0
eq(W.matches(W.byID[17574],"In bags"),false,"bank never satisfies In bags")
bags[herb]=2

command("plan")
eq(visible("Turn tracker on"),true,"plan opt-in")
eq(visible("Bags + bank"),true,"default stock mode")
eq(visible("|cff80caffWithdraw 4|r","label"),true,"withdrawal listed with the item")
eq(visible("2","label"),true,"two herbs still needed")
click("Turn tracker on")
eq(W.db.tracker.enabled,true,"tracking enabled")
eq(W.trackerFrame:IsVisible(),true,"tracker appears beside Workshop")
click("Tracker items")
eq(managerRow(herb).bank.text,"1","bank column")
eq(managerRow(herb).bags.text,"2","bags column")
eq(managerRow(fire).toggle.text,"Hide","included even when complete")
eq(managerRow(fire).goal.text,"|cff80caff5|r","blue if in bank")
eq(managerRow(vial).goal.text,"|cff8ae68c5|r","green in bags")
managerRow(fire):click()
eq(visible("Withdraw 4 from your bank.\nNeed 0","label"),true,"bank hint at goal")
eq(visible("Gathering saves  16000c each","label"),true,"bank hint and savings appear together")
click("Bags + bank")
eq(visible("Bags only"),true,"switch inventory mode")
eq(target(herb).missing,3,"ignore bank for shopping")
eq(target(fire).missing,4,"ignore bank for tracking")
eq(managerRow(fire).bank.text,"4","can still inspect bank")
eq(select(4,W.plan(true))[17574].profit,9700,"no change to margin")
click("Shopping list")
eq(visible("|cff80caffWithdraw 4|r","label"),false,"no withdrawal in bags-only mode")
click("Bags only")
W.frame:Hide()
local overlay=W.trackerFrame
eq(overlay:IsVisible(),true,"overlay outside Workshop")
eq(overlay.parent,UIParent,"separate from profession and auction frames")
eq(overlay.mode.text,"Bags + bank","mode on overlay")
eq(itemRow(herb).progress.text,"|cfffae7bf3 / 5|r","amount wanted")
eq(itemRow(fire).progress.text,"|cff80caff5 / 5|r","met with bank")
eq(itemRow(vial).progress.text,"|cff8ae68c7 / 5|r","actual amount above goal")
eq(itemRow(vial).need.text,"0","excess visible at zero need")
local tip={}
C_Map.GetMapInfo=function(map) return {name=W.zoneNames[map]} end
GameTooltip.AddLine=function(_,label) tip[#tip+1]=label end
GameTooltip.AddDoubleLine=function() error("no quantity pairs on tracker icons") end
eq(itemRow(herb).scripts.OnEnter,nil,"no popup across tracker rows")
local icon=itemRow(herb).iconButton
icon.scripts.OnEnter(icon)
eq(tip[1],"Herbalism 270","herb gathering method")
eq(tip[2]:find("%(%d+%-%d+%)")~=nil,true,"show zone levels on the same line as coordinates")
eq(tip[2]:find("%d+%.%d, %d+%.%d")~=nil,true,"zone includes a matching point")
eq(#tip<=5,true,"limit number of areas")
tip={}
icon=itemRow(vial).iconButton
icon.scripts.OnEnter(icon)
eq(tip[1]:match("^Stormwind City  ·  %d+%.%d, %d+%.%d$")~=nil,true,"vendor city and matching coordinates")
eq(tip[2],"Edna Mullby  ·  Reported","show a seller with provenance")
icon.scripts.OnLeave(icon)
local reads=bankReads
bags[fire],bank[fire]=5,0
send("PLAYERBANKSLOTS_CHANGED")
send("BAG_UPDATE_DELAYED")
send("BANKFRAME_CLOSED")
eq(bankReads,reads,"defer while inventory settles")
advance(.3)
eq(bankReads-reads,3,"one inventory pass for event burst")
eq(itemRow(fire).progress.text,"|cff8ae68c5 / 5|r","withdrawal moves from blue to green")
eq(itemRow(fire).entry.have,5,"transfer never doubles holdings")
bags[herb]=4
stockChange()
eq(itemRow(herb).progress.text,"|cff80caff5 / 5|r","goal remains at completion")
eq(#select(2,W.plan()),0,"covered targets outlive shopping list")
bags[herb]=5
stockChange()
eq(itemRow(herb).progress.text,"|cff8ae68c6 / 5|r","bank surplus remains visible")
bags[herb]=2
stockChange()
eq(itemRow(herb).entry.missing,2,"using ingredients reopens goal")
bank[herb]=3
stockChange("PLAYERBANKSLOTS_CHANGED")
eq(itemRow(herb).entry.missing,0,"bank-only changes update tracker")
itemRow(herb).dismiss:click()
eq(itemRow(herb),nil,"dismiss a complete material")
eq(#overlay.items,2,"only one row dismissed")
eq(W.db.plan[17574],5,"dismissal never edits planned crafts")
bank[herb]=0
stockChange("BANKFRAME_OPENED")
eq(itemRow(herb),nil,"explicit dismissal survives changes")
eq(target(herb).missing,3,"dismissed items remain in shopping")
W.init()
send("PLAYER_LOGIN")
eq(itemRow(herb),nil,"dismissal persists across reload")
eq(W.trackerFrame,overlay,"reuse one frame")
overlay.title:click()
eq(overlay:IsVisible(),true,"stay visible beside the menu")
eq(W.frame.selectedTab,2,"title opens plan")
eq(managerRow(herb).toggle.text,"Show","restore individual item")
managerRow(herb).toggle:click()
eq(managerRow(herb).toggle.text,"Hide","restored")
W.frame:Hide()
eq(itemRow(herb).entry.missing,3,"restored correct goal")
itemRow(fire):click()
eq(managerRow(fire).selection:IsVisible(),true,"jump to selected material")
managerRow(fire).toggle:click()
W.frame:Hide()
eq(itemRow(fire),nil,"menu can dismiss")
itemRow(herb).dismiss:click()
itemRow(vial).dismiss:click()
eq(overlay:IsVisible(),false,"hide an empty overlay")
command("items")
eq(managerRow(vial).toggle.text,"Show","completed and hidden can be restored")
managerRow(vial).toggle:click()
W.frame:Hide()
eq(#overlay.items,1,"individual restore leaves other hidden items alone")
eq(itemRow(vial).entry.missing,0,"complete item restored")
command("items")
click("Show all")
eq(next(W.db.tracker.hidden),nil,"restore all")
click("+")
W.frame:Hide()
eq(itemRow(vial).entry.goal,6,"adjusting crafts updates goal")
eq(itemRow(vial).entry.withdraw,1,"new goal uses the bank")
overlay.fold:click()
eq(overlay.height,36,"collapse to title")
eq(itemRow(vial),nil,"collapsed rows hidden")
stockChange()
eq(overlay.height,36,"collapse survives bag event")
overlay.fold:click()
eq(overlay.height,115,"fit only visible rows")
overlay.GetLeft=function() return 319 end
overlay.GetTop=function() return 909 end
overlay.title.scripts.OnDragStart()
overlay.title.scripts.OnDragStop()
eq(W.db.tracker.x,319,"saved horizontal position")
eq(W.db.tracker.y,-171,"saved vertical position")
command("reset")
eq(W.db.tracker.x,nil,"recenter also resets tracker")
eq(W.db.tracker.y,nil,"clear vertical position")
W.frame:Hide()
command("track")
eq(overlay:IsVisible(),false,"slash hides tracker")
reads=bankReads
stockChange()
eq(bankReads,reads,"no hidden inventory polling")
command("track")
eq(overlay:IsVisible(),true,"slash restores tracker")
for _,mode in ipairs({"nil","small","error","secret"}) do
    bad=mode
    issecretvalue=function(v) return v==123456 end
    stockChange()
    eq(itemRow(herb).entry.bank,nil,"unavailable bank "..mode)
    eq(itemRow(herb).entry.have,2,"fall back to bags "..mode)
end
bad,issecretvalue=nil,nil
stockChange()
eq(itemRow(vial).entry.withdraw,1,"recover bank data")

-- Aggregate repeated materials across recipes and separate characters.
W.db.plan={[17574]=5,[17575]=4}
bags[herb],bank[herb]=3,2
stockChange()
eq(itemRow(herb).entry.goal,9,"one goal across both recipes")
eq(itemRow(herb).entry.missing,4,"inventory applied once")
local character=CraftingWorkshopDB
CraftingWorkshopDB=nil
W.init()
send("PLAYER_LOGIN")
eq(overlay:IsVisible(),false,"no cross-character overlay")
eq(next(W.db.plan),nil,"no cross-character goals")
CraftingWorkshopDB=character
W.init()
send("PLAYER_LOGIN")
eq(itemRow(herb).entry.goal,9,"original character restored")

-- Only material inputs for the chosen route count. No trial ingredients
-- from rejected recipes and no phantom targets for surplus output.
local bolt,linen,thread=2996,2589,2320
W.db.plan={[7623]=1}
W.db.known[2963]=true
W.saveCheck(bolt,{1,10})
W.saveCheck(linen,{200,20})
W.refresh()
eq(target(linen),nil,"discard material from rejected route")
eq(target(bolt).goal,3,"cheaper to acquire all bolts")
W.saveCheck(bolt,{1000,10})
W.saveCheck(linen,{5,50})
W.refresh()
eq(target(linen).goal,6,"collect cloth when making bolts")
eq(target(bolt),nil,"no double goal for output already scheduled")
bank[linen]=6
stockChange()
eq(itemRow(linen).entry.withdraw,6,"bank counts for raw intermediate supplies")
eq(itemRow(linen).entry.missing,0,"complete nested input stays")
bank[bolt]=1
stockChange()
eq(itemRow(linen).entry.goal,4,"banked bolt replaces one planned craft")
eq(itemRow(bolt).entry.withdraw,1,"only the bolt to be collected")
W.db.yields[2963]=2
bank[bolt]=0
W.db.plan={[7623]=2}
W.refresh()
eq(target(bolt),nil,"spare production is never bag stock")
eq(target(linen).goal,6,"yield-aware raw requirement")
-- On the tenth visible material there is still no pager. When the
-- eleventh arrives we can reach it, then scroll back by removing it.
W.db.plan={}
local watch=W.db.tracker.gathering
local n=0
for id in pairs(W.spots) do
    watch[id]=true
    n=n+1
    if n==10 then break end
end
W.refreshTracker()
eq(#overlay.items,10,"ten visible materials")
eq(overlay.rows[10]:IsVisible(),true,"tenth visible without paging")
eq(overlay.height,255,"ten compact rows")
eq(overlay.width,326,"no wider for location information")
eq(overlay.pager:IsVisible(),false,"no paging at ten")
overlay.scripts.OnMouseWheel(overlay,-1)
eq(overlay.offset,0,"no scrolling at ten")
for id in pairs(W.spots) do
    if not watch[id] then
        W.toggleGatheringItem(id)
        eq(overlay.pager:IsVisible(),true,"page control appears at eleven")
        overlay.down:click()
        eq(overlay.offset,1,"last window starts at two")
        W.toggleGatheringItem(id)
        eq(overlay.offset,0,"no stale scroll after shrinking")
        break
    end
end
W.db.tracker.gathering={}
W.db.plan={[7623]=1,[17574]=2,[17575]=1,[17580]=2,[17571]=3,[17576]=2,[1251734]=2}
W.refresh()
eq(#overlay.items>10,true,"long plan")
eq(overlay.height,305,"bounded tracker height with a next craft")
eq(overlay.nextCraft:IsVisible(),true,"show the first intermediate")
eq(overlay.pager:IsVisible(),true,"paging exists")
eq(overlay.up.enabled,false,"at start")
overlay.down:click()
eq(overlay.offset>0,true,"page forward")
local last=overlay.items[#overlay.items]
eq(itemRow(last.item)~=nil,true,"last row reachable")
overlay.up:click()
eq(overlay.offset,0,"page back")
overlay.scripts.OnMouseWheel(overlay,-1)
eq(overlay.offset,1,"mouse wheel")
W.db.plan={[17574]=1}
stockChange()
eq(overlay.offset,0,"shrink clamps offset")
itemRow(fire).dismiss:click()
command("plan")
click("Remove")
W.frame:Hide()
eq(next(W.db.tracker.hidden),nil,"empty plan clears old exclusions")
eq(overlay:IsVisible(),false,"no overlay without a plan")
W.changePlan(17574,1)
eq(itemRow(fire)~=nil,true,"a fresh plan can show the same material")
command("plan")
click("Turn tracker off")
W.frame:Hide()
eq(overlay:IsVisible(),false,"disable from plan")
eq(W.db.plan[17574],1,"stopping never clears crafts")
-- More than one intermediate recipe must not displace all actual
-- locations from the compact hover.
W.db.plan={[17566]=1}
W.toggleTracker()
tip={}
icon=itemRow(7076).iconButton
icon.scripts.OnEnter(icon)
local text=table.concat(tip," ")
eq(text:find("Greater Obsidian Elemental",1,true)~=nil,true,"mob visible despite two unchecked transmutes")
eq(text:find("65%.0, %d+%.%d")~=nil,true,"creature position is visible")
eq(#tip<=5,true,"short hover even with several source types")
print("Passed "..checks.." tracker, inventory and material goal assertions.")
