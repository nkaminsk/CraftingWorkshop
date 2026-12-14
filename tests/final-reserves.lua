-- A confirmed final craft remains a finished item even if the remaining plan
-- later finds a new route that could use it as an ingredient.
local W=dofile("tests/client.lua")
local api=C_TradeSkillUI
local bank,casts={},0
W.atProfession=true
function C_Item.GetItemCount(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
function api.GetBaseProfessionInfo() return {professionName=W.activeJob} end
function api.GetRecipeInfo(id)
    return {recipeID=id,learned=true,craftable=true,canCreateMultiple=true}
end
function api.GetRecipeRequirements() return {} end
function api.GetRecipeCooldown() end
function api.GetCraftableCount() return 99 end
function api.CraftRecipe(id,count)
    casts=casts+1
    assert(count==1)
end
local function final(id)
    local r=W.byID[id]
    W.activeJob=r.job
    return {recipe=r,times=W.db.plan[id],final=true}
end
local function cast(step)
    local before=casts
    W.startBatch(step,W.batchAction(step))
    assert(casts==before+1,"one native request")
    local r=step.recipe
    for _,mat in ipairs(r.mats) do bags[mat[1]]=bags[mat[1]]-mat[2] end
    send("UNIT_SPELLCAST_SUCCEEDED","player","craft-"..casts,r.id)
    send("UNIT_SPELLCAST_SUCCEEDED","player","craft-"..casts,r.id)
    bags[r.item]=(bags[r.item] or 0)+W.yield(r)
    send("BAG_UPDATE_DELAYED")
    advance(1)
end
local function target(id)
    for _,row in ipairs(select(5,W.plan())) do
        if row.item==id then return row end
    end
    error("missing target "..id)
end

-- The remaining Earth to Water goal could otherwise take the newly created
-- Life and turn it straight back into Earth. Exercise both sourcing modes.
local earth,life,water=7076,12803,7080
W.db.known={[17561]=true,[17565]=true,[17566]=true}
for _,own in ipairs({false,true}) do
    W.db.makeIntermediates=own
    W.db.plan={[17561]=1,[17566]=1}
    bags={[earth]=1}
    cast(final(17566))
    local finished=W.planStock(life)
    assert(finished.available==0 and finished.have==1 and finished.reserved==1)
    local _,buy,_,_,_,parts=W.plan()
    assert(#buy==1 and buy[1].count==1,"need another input after the first final")
    if own then
        assert(parts[1].recipe.id==17565 and buy[1].item==life)
        assert(W.batchAction(parts[1]).kind=="blocked","cannot reverse the finished item")
        bags[life]=2
        cast(parts[1])
        assert(W.planStock(earth).available==1,"intermediates are usable")
    else
        assert(buy[1].item==earth)
        bags[earth]=1
    end
    cast(final(17561))
    assert(bags[life]==1 and bags[water]==1 and not next(W.db.plan))
    assert(W.planStock(life).available==1,"finished queue releases protected units")
end

-- A free Copper Bar changes the cost comparison for Copper Bolts. Keep the
-- regular input available but never spend the extra bar queued to keep.
local ore,bar,bolts=2770,2840,4359
W.db.known={[2657]=true,[3922]=true,[3926]=true}
W.db.makeIntermediates=false
W.db.plan={[2657]=1,[3926]=1}
bags={[ore]=1,[bar]=1,[2589]=2}
W.saveCheck(ore,{15,10})
W.saveCheck(bar,{10,10})
W.saveCheck(bolts,{5,10})
cast(final(2657))
local _,buy,parts=W.plan()
assert(#parts==0 and #buy==1 and buy[1].item==bolts and buy[1].count==2)
assert(target(bar).have==2 and target(bar).goal==2)
bags[bolts]=2
cast(final(3926))
assert(bags[bar]==1 and bags[4363]==1)

-- A partial batch of Fire Oil makes two units. Add a new elixir goal,
-- remove the remaining oil craft, and reopen the saved plan.
local oil=6371
W.db.known={[7837]=true,[7845]=true}
W.db.plan={[7837]=2}
bags={[6359]=2,[3371]=1,[3356]=3,[3372]=3}
cast(final(7837))
assert(W.db.plan[7837]==1 and W.planStock(oil).reserved==2)
W.changePlan(7845,2)
W.changePlan(7837,-1)
W.init()
bank[oil]=2
local row=target(oil)
assert(row.have==4 and row.goal==6 and row.withdraw==0 and row.missing==2)
assert(W.batchAction(final(7845)).count==1,"the two saved oils can stay in the bank")
assert(W.matches(W.byID[7845],"In bags"),"bank can cover a final-output reservation")
W.db.tracker.bagsOnly=true
local carried=target(oil)
assert(carried.missing==4 and carried.have==2 and carried.reserved==2)
assert(W.batchAction(final(7845)).kind=="blocked","ignore bank holdings in Bags only")
assert(not W.matches(W.byID[7845],"In bags"),"set-aside output does not count toward craft readiness")
SlashCmdList.CRAFTINGWORKSHOP(W.byID[7845].name)
local oilRow=materialButton(oil)
assert(oilRow.stock.text=="|cffbac4ce2|r" and find("Missing reagents for one craft.","label"))
local tip={}
GameTooltip.AddLine=function(_,line) tip[#tip+1]=line end
oilRow.iconButton.scripts.OnEnter(oilRow.iconButton)
assert(table.concat(tip," "):find("2 set aside for finished crafts",1,true))
oilRow.iconButton.scripts.OnLeave(oilRow.iconButton)
W.frame:Hide()
W.db.tracker.bagsOnly=false
bags[oil],bank[oil]=0,6
assert(target(oil).withdraw==4,"leave both protected oils in the bank")
assert(W.batchAction(final(7845)).kind=="blocked","bank-only ingredients cannot authorize a cast")
bags[oil],bank[oil]=2,4
assert(target(oil).withdraw==2 and W.batchAction(final(7845)).count==1)
bags[oil],bank[oil]=4,2
assert(target(oil).withdraw==0 and W.batchAction(final(7845)).count==2)
bank[oil]=0
assert(target(oil).missing==2 and W.batchAction(final(7845)).count==1)
bags[oil],bank[oil]=6,0
assert(W.batchAction(final(7845)).count==2)
W.changePlan(7845,-2)
W.changePlan(7845,3)
assert(W.batchAction(final(7845)).count==3,"manually clearing the queue releases outputs")

-- An item that leaves the character must not consume future pickups.
W.db.reserved[oil]=2
bags[oil]=0
send("BAG_UPDATE_DELAYED")
advance(.3)
bags[oil]=2
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(target(oil).missing==4 and W.batchAction(final(7845)).count==1)
-- Sold after confirmation, either before the first bag event or between
-- that event and the final inventory check. The next pickup is free to use.
for _,seen in ipairs({true,false}) do
    W.db.plan={[7837]=2}
    bags={[6359]=2,[3371]=1,[3356]=3,[3372]=3}
    local step=final(7837)
    W.startBatch(step,W.batchAction(step))
    send("UNIT_SPELLCAST_SUCCEEDED","player","oil-"..casts,7837)
    if seen then
        bags[oil]=2
        send("BAG_UPDATE_DELAYED")
        advance(.26)
        assert(W.db.reserved[oil]==2)
    end
    bags[oil]=0
    send("BAG_UPDATE_DELAYED")
    advance(.26)
    if seen then assert(not W.awaitingOutput(oil),"a sold delivery must stay confirmed") end
    advance(4)
    assert(not W.db.reserved[oil],"drop undelivered reservations after settlement")
    bags[oil]=2
    send("BAG_UPDATE_DELAYED")
    advance(.3)
    assert(W.planStock(oil).available==2)
    W.changePlan(7837,-1)
end
print("Passed final output, partial batch, bank and saved plan checks.")
