-- Stock at, above and below a goal through the real WoW frame handlers.
local W=dofile("tests/client.lua")
local checks=0
local function eq(actual,expected,why)
    assert(actual==expected,why.." (got "..tostring(actual)..", wanted "..tostring(expected)..")")
    checks=checks+1
end
local command=SlashCmdList.CRAFTINGWORKSHOP
local ice,herb,vial,fire=13467,13463,8925,7068
local mana=W.byID[17580]
local bank={}
C_Map.GetMapInfo=function(id) return {name=W.zoneNames[id],mapType=3} end
C_Item.GetItemCount=function(id,withBank)
    return (bags[id] or 0)+(withBank and bank[id] or 0)
end
local function update()
    send("BAG_UPDATE_DELAYED")
    send("PLAYERBANKSLOTS_CHANGED")
    advance(.3)
end
local function click(label) find(label,"Button"):click() end
local function savings(unit,why)
    local expected="Gathering saves  "..W.money(unit)..(unit and " each" or "")
    eq(pcall(find,expected,"label"),true,why)
end
local function tracker(id)
    for _,row in ipairs(W.trackerFrame.rows) do
        if row:IsVisible() and row.entry.item==id then return row end
    end
end
local function checkRow(id,have,goal,need,price,withdraw)
    local row=materialButton(id)
    local entry=row.entry
    eq(entry.have,have,"actual stock")
    eq(entry.goal,goal,"goal")
    eq(entry.used,math.min(have,goal),"only reserve planned quantity")
    eq(entry.extra,math.max(0,have-goal),"excess")
    eq(entry.withdraw,withdraw,"withdraw only what will be used")
    eq(row.count:GetText(),tostring(need),"Need column")
    eq(row.price:GetText(),W.money(price),"Cost each")
    if row.toggle:IsVisible() then
        eq(row.bags:GetText(),tostring(entry.bags),"uncapped bag amount")
        eq(row.bank:GetText(),entry.bank and tostring(entry.bank) or "?","bank amount")
        eq(row.goal:GetText(),W.goalColor(entry)..goal.."|r","color follows stock and withdrawal")
    else
        eq(row.progress:GetText(),W.goalColor(entry)..have.." / "..goal.."|r","uncapped shopping list amount")
    end
    return row
end

W.db.known[mana.id]=true
W.saveCheck(mana.item,{28000,50})
W.saveCheck(ice,{3000,2,3200,30})
W.saveCheck(herb,{4000,60})
bags[herb],bags[vial],bags[ice]=16,18,5
W.db.plan={[mana.id]=8}
command("plan")
local row=checkRow(ice,5,8,3,(3000*2+3200)/3,0)
row:click()
savings((3000*2+3200)/3,"use average cost for the three missing herbs")
local margin=select(4,W.plan(true))[mana.id].profit
eq(find("Sale  "..W.money(28000*8),"label"):IsVisible(),true,"queued sale value")
eq(find("Profit  "..W.ui.priceColor(margin*8),"label"):IsVisible(),true,"queued profit")
bags[ice]=8
update()
row=checkRow(ice,8,8,0,3000,0)
eq(row.selection:IsVisible(),true,"retains selection when covered")
eq(row.source:GetText(),"|cff8ae68cIn bags|r","covered material")
eq(#select(2,W.plan()),0,"no purchases for a complete plan")
savings(3000,"replacement value at the exact goal")
bags[ice]=12
update()
row=checkRow(ice,12,8,0,3000,0)
eq(row.selection:IsVisible(),true,"retains selection above goal")
eq(find("Goal met in bags.\nNeed 0  ·  4 extra","label"):IsVisible(),true,"surplus in details")
savings(3000,"per-unit value above the goal")
eq(find("Winterspring (53-60)","label"):IsVisible(),true,"covered zone still available")
eq(select(4,W.plan(true))[mana.id].profit,margin,"profit stable with surplus")
local tip={}
GameTooltip.AddDoubleLine=function(_,key,value) tip[key]=value end
local zone=find("Winterspring (53-60)","label").parent.infoButton
zone.scripts.OnEnter(zone)
eq(tip["Estimated savings per unit"],W.money(3000),"zone tooltip keeps savings for surplus")
row.iconButton.scripts.OnEnter(row.iconButton)
eq(tip["Still needed"],"0","zero in tooltip")
eq(tip["Extra"],"4","surplus in tooltip")
eq(tip["Replacement each · Item check"],W.money(3000),"tooltip unit price")
checkRow(vial,18,8,0,500,0):click()
eq(pcall(find,"Gathering saves  3000c each","label"),false,"no stale savings for a vendor item")
eq(pcall(find,"Gathering saves  500c each","label"),false,"no gathering value for a vendor-only vial")
eq(pcall(find,"Need 0  ·  10 extra","label"),true,"vendor surplus still shown")
materialButton(ice):click()
click("Turn tracker on")
click("Tracker items")
row=checkRow(ice,12,8,0,3000,0)
savings(3000,"tracker manager surplus")
eq(row.bags:GetText(),"12","uncapped manager amount")
row.toggle:click()
savings(3000,"hiding from the overlay leaves the estimate visible")
click("Shopping list")
checkRow(ice,12,8,0,3000,0)
W.frame:Hide()
eq(tracker(ice),nil,"manual hide respected")
command("items")
materialButton(ice).toggle:click()
W.frame:Hide()
eq(tracker(ice).progress:GetText(),"|cff8ae68c12 / 8|r","restored overlay quantity")
eq(tracker(ice).need:GetText(),"0","overlay keeps zero")
bags[ice],bank[ice]=1,11
update()
eq(tracker(ice).progress:GetText(),"|cff80caff12 / 8|r","moving items never doubles stock")
eq(tracker(ice).need:GetText(),"0","bank surplus still at zero")
tracker(ice):click()
row=checkRow(ice,12,8,0,3000,7)
savings(3000,"surplus backed by the bank in the manager")
eq(row.bank:GetText(),"11","bank still shows the extra four")
click("Shopping list")
row=checkRow(ice,12,8,0,3000,7)
savings(3000,"surplus backed by the bank in the plan")
eq(pcall(find,"Withdraw 7 from your bank.\nNeed 0  ·  4 extra","label"),true,"withdrawal survives alongside savings")
eq(row.source:GetText(),"|cff80caffWithdraw 7|r","avoid withdrawing the extra")
eq(#row:GetParent().data,3,"one material row per input")
click("Bags + bank")
checkRow(ice,1,8,7,(3000*2+3200*5)/7,0)
savings((3000*2+3200*5)/7,"bags only recalculates the shortfall average")
click("Bags only")
bank[ice]=5
update()
row=checkRow(ice,6,8,2,3000,5)
eq(row.source:GetText(),"Item check\n|cff80caffWithdraw 5|r","partial withdrawal separate from purchase")
eq(select(2,W.plan())[1].count,2,"only two remaining units purchased")
bags[ice],bank[ice]=12,0
update()
W.changePlan(mana.id,6)
checkRow(ice,12,14,2,3000,0)
W.changePlan(mana.id,-6)
checkRow(ice,12,8,0,3000,0)
savings(3000,"reducing plan below stock retains per-unit value")
W.saveCheck(ice,{})
update()
checkRow(ice,12,8,0,nil,0)
savings(nil,"unknown replacement price displayed as a dash")
eq(pcall(find,"Gathering saves  3000c each","label"),false,"expired quote removed")
eq(select(4,W.plan(true))[mana.id].profit,nil,"unknown price never becomes free")
W.saveCheck(ice,{3000,1})
bags[ice]=5
update()
checkRow(ice,5,8,3,nil,0)
savings(nil,"partial supply cannot price all three herbs")
bags[ice]=100000
update()
checkRow(ice,100000,8,0,3000,0)
savings(3000,"large surplus still quotes a single item")
eq(#select(2,W.plan()),0,"no purchasing at large surplus")

-- A second recipe uses the same herb. Reserve once across both recipes.
W.db.known[17574]=true
W.saveCheck(fire,{16000,10})
bags[herb],bank[herb]=16,8
W.changePlan(17574,5)
row=checkRow(herb,24,21,0,4000,5)
eq(row.entry.extra,3,"shared surplus")
local purchases=select(2,W.plan())
eq(#purchases,1,"no extra purchase for the shared material")
eq(purchases[1].item,fire,"other missing material still purchased")

-- Subcrafts have a separate unit estimate. Raw material excess stays visible.
local linen,bolt,thread=2589,2996,2320
W.db.known[2963],W.db.known[7623]=true,true
W.db.plan={[7623]=1}
W.saveCheck(bolt,{500,10})
W.saveCheck(linen,{10,20})
bags[linen],bags[thread]=10,1
update()
checkRow(linen,10,6,0,10,0)
row=materialButton(bolt)
eq(row.entry.craft.id,2963,"intermediate work order")
eq(row.price:GetText(),W.money(20),"intermediate unit price")
eq(row.source:GetText(),"Make first","work order source")
eq(#select(2,W.plan()),0,"covered subcraft materials not purchased")
print("Passed "..checks.." surplus, visibility and plan pricing assertions.")
