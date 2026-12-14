-- Run from CraftingWorkshop with lua tests/batch.lua ./
local W=dofile("tests/client.lua")
local api=C_TradeSkillUI
local oil,fish,vial=7837,6359,3371 -- two fish and one vial produce two Fire Oil
local bolt,robe,linen,cloth,thread=2963,7623,2589,2996,2320
local job,cap,ready,linked,combat="Alchemy",20,true,false,false
local learned,craftable,multiple,met=true,true,true,true
local cooldown,otherItem,slots,charges
local requests={}
function InCombatLockdown() return combat end
function api.IsTradeSkillReady() return ready end
function api.IsTradeSkillLinked() return linked end
function api.GetBaseProfessionInfo() return {professionName=job} end
function api.GetRecipeInfo(id)
    return {recipeID=id,learned=learned,craftable=craftable,canCreateMultiple=multiple}
end
function api.GetRecipeSchematic(id)
    local schema=sampleSchematic(id)
    if slots~=nil then schema.reagentSlotSchematics=slots end
    if otherItem then schema.outputItemID=otherItem end
    return schema
end
function api.GetRecipeRequirements() return {{met=met}} end
function api.GetRecipeCooldown() return cooldown,nil,charges end
function api.GetCraftableCount() return cap end
function api.CraftRecipe(id,count)
    requests[#requests+1]={id,count} -- native request has no return value
end
function C_Item.GetItemCount(id,includeBank)
    return (bags[id] or 0)+(includeBank and id==fish and 100 or 0)
end
local function final(id)
    return {recipe=W.byID[id],times=W.db.plan[id],final=true}
end
local function part()
    local _,_,_,_,_,steps=W.plan()
    local row=assert(steps[1])
    assert(row.recipe.id==bolt)
    return {recipe=row.recipe,times=row.times,final=false}
end
local function preview(step,n)
    local action=W.batchAction(step)
    assert(action.kind=="craft" and action.count==n,"expected "..n.." crafts, got "..tostring(action.label))
    return action
end
local function press(step,n)
    local before=#requests
    local shown=preview(step,n)
    W.startBatch(step,shown)
    assert(#requests==before+1 and requests[#requests][1]==step.recipe.id and requests[#requests][2]==n)
    assert(W.batchAction(step).kind=="busy","prevent a second submission while waiting")
    return shown
end
local function settle()
    send("BAG_UPDATE_DELAYED")
    advance(1)
end
local function success(guid,id) send("UNIT_SPELLCAST_SUCCEEDED","player",guid,id) end

W.atProfession,W.activeJob=true,job
W.db.known={[oil]=true,[bolt]=true,[robe]=true}
W.refreshJobs()
W.db.tracker.bagsOnly=false
W.db.plan={[oil]=5}
bags[fish],bags[vial]=7,10
local step=final(oil)
local initial=preview(step,3) -- carried fish limit the batch even with the bank enabled
assert(initial.label=="Create 3 of 5")
local function unsafe(reason)
    local action=W.batchAction(step)
    assert(action.kind=="blocked" and action.count==0 and action.label=="Create 0 of 5",reason)
    assert(action.hint and action.hint~="",reason.." needs a hint")
    W.startBatch(step,initial)
    W.startBatch(step,action)
    assert(#requests==0 and not opened,reason.." at click time")
    return action
end
W.atProfession=nil
local closed=unsafe("closed profession")
assert(closed.hint:find("Profession") and closed.hint:find("Alchemy"))
W.atProfession=true
W.startBatch(step,closed)
assert(#requests==0 and not opened,"a disabled action cannot turn into a craft after opening")
combat=true unsafe("combat") combat=false
linked=true unsafe("linked profession") linked=false
api.IsTradeSkillGuildMember=function() return true end
unsafe("viewing another guild member")
api.IsTradeSkillGuildMember=nil
api.GetRemainingRecasts=function() return 1 end
unsafe("native batch running")
api.GetRemainingRecasts=nil
ready=false unsafe("loading profession") ready=true
job="Tailoring" unsafe("wrong live profession") job="Alchemy"
W.activeJob="Tailoring" unsafe("wrong scanned profession") W.activeJob="Alchemy"
learned=false unsafe("unlearned") learned=true
craftable=false unsafe("not craftable") craftable=true
cap=0 unsafe("no craftable batches") cap=20
local craftableCount=api.GetCraftableCount
api.GetCraftableCount=function() error("data unavailable") end
unsafe("recipe query failed")
api.GetCraftableCount=craftableCount
met=false unsafe("missing requirement") met=true
cooldown=60 unsafe("cooldown") charges=2 preview(step,2) cooldown,charges=nil,nil
otherItem=1 unsafe("different output") otherItem=nil
slots={{required=true,quantityRequired=1,reagents={{itemID=fish}}},
    {required=true,quantityRequired=1,reagents={{itemID=vial}}}}
unsafe("recipe now requires a different number of fish")
slots[1].quantityRequired=2
preview(step,3)
slots[2].reagents[2]={itemID=1}
unsafe("reagent requires a choice")
slots=nil
local readSchematic=api.GetRecipeSchematic
local function malformed(reason,edit)
    local schema=sampleSchematic(oil)
    edit(schema,schema.reagentSlotSchematics[1])
    api.GetRecipeSchematic=function() return schema end
    unsafe(reason)
    api.GetRecipeSchematic=readSchematic
end
malformed("missing inputs",function(s) s.reagentSlotSchematics=nil end)
malformed("unconfirmed recipe",function(s) s.recipeID=nil end)
malformed("output changed to a range after preview",function(s) s.quantityMax=4 end)
malformed("different guaranteed output",function(s) s.quantityMin,s.quantityMax=3,5 end)
malformed("missing required flag",function(_,s) s.required=nil end)
malformed("currency",function(_,s) s.reagents[1].currencyID=1 end)
malformed("hidden cost",function(_,s) s.hiddenInCraftingForm=true end)
malformed("non-basic slot",function(_,s) s.reagentType=2 end)
malformed("variable cost",function(_,s) s.variableQuantities={{quantity=2,reagent={itemID=fish}}} end)
bags[fish]=0 unsafe("bank-only supplies") bags[fish]=7
function issecretvalue(value) return value==0 end
unsafe("unreadable starting output count")
issecretvalue=nil
multiple=false preview(step,1) multiple=true
cap=2
preview(step,2)
W.startBatch(step,initial)
assert(#requests==0,"refresh a changed craftable amount before acting")
cap=20
W.changePlan(oil,-1)
W.startBatch(step,initial)
assert(#requests==0,"stale queue amount even when the bag limit is unchanged")

step=final(oil)
local shown=press(step,3)
W.startBatch(step,shown)
send("UNIT_SPELLCAST_SUCCEEDED","party1","other",oil)
success("other-recipe",bolt)
assert(#requests==1 and W.db.plan[oil]==4,"only our own successful casts count")
success("first",oil)
success("first",oil)
assert(W.db.plan[oil]==3 and W.awaitingOutput(W.byID[oil].item),
    "confirmed cast gets credit before inventory arrives")
assert(not W.awaitingOutput(W.byID[robe].item),"waiting is specific to one output")
bags[fish],bags[vial],bags[6371]=5,9,2
send("UNIT_SPELLCAST_INTERRUPTED","player","second",oil)
settle()
assert(W.db.plan[oil]==3,"one confirmed cast, not output units or duplicate events")
success("late",oil)
assert(W.db.plan[oil]==3 and #requests==1,"interruption ends ownership")

bags[fish]=20
press(final(oil),3) -- queue is now the limit
W.changePlan(oil,-9999)
W.changePlan(oil,3)
bags[6371]=4 -- Stock can reach the player before the cast confirmation.
success("old-batch",oil)
send("UNIT_SPELLCAST_FAILED","player","old-failure",oil)
settle()
assert(W.db.plan[oil]==3,"never debit a replacement queue entry")
press(final(oil),3)
for i=1,3 do success("finished-"..i,oil) end
bags[6371]=8 -- Two of the three casts have reached the bags.
settle()
assert(W.batchAction(nil).kind=="busy" and W.awaitingOutput(W.byID[oil].item),
    "partial delivery cannot restart the order")
bags[6371]=10
settle()
assert(not W.awaitingOutput(W.byID[oil].item) and W.batchAction(nil).kind~="busy","delivery releases the batch")
assert(not W.db.plan[oil] and #requests==3,"completed final removed without another request")

-- The same bolt recipe is both a generated step and an explicit final goal.
job,W.activeJob="Tailoring","Tailoring"
W.db.makeIntermediates=true
W.db.plan={[bolt]=1,[robe]=1}
bags[linen],bags[thread]=8,1
local first=part()
assert(first.times==3)
local early=W.batchAction(final(bolt))
assert(early.kind=="blocked" and early.label=="Create 0 of 1" and early.hint:find("step 1",1,true),
    "finish the robe's bolts before the final bolt")
local boltAction=press(first,3)
success("bolt-1",bolt)
send("UNIT_SPELLCAST_FAILED","player","bolt-2",bolt)
settle()
assert(part().times==3 and W.db.plan[bolt]==1,"intermediate casts grant no queue credit")
assert(W.batchAction(part()).kind=="busy","interrupted batch still waits for its successful output")
bags[linen],bags[cloth]=6,1
settle()
assert(part().times==2,"only received materials reduce generated needs")
W.startBatch(first,boltAction)
assert(#requests==4,"stale intermediate must be recalculated")
local second=press(part(),2)
success("bolt-3",bolt)
success("bolt-4",bolt)
advance(.7)
W.startBatch(part(),second)
assert(#requests==5 and W.batchAction(part()).kind=="busy","delayed bag update cannot duplicate parts")
bags[linen],bags[cloth]=2,3
settle()
advance(30)
local _,_,_,_,_,parts=W.plan()
assert(#parts==0 and W.db.plan[bolt]==1 and W.db.plan[robe]==1)
preview(final(bolt),1) -- Three existing bolts cover the robe.
assert(#requests==5,"bag updates and timers never start the next step")
press(final(robe),1)
advance(16)
success("late-timeout",robe)
assert(W.db.plan[robe]==1 and #requests==6,"timeout ends ownership without repeating or deducting")
press(final(robe),1)
W.changePlan(robe,2)
function UnitCastingInfo() return "Robe",nil,nil,nil,nil,true,nil,false,robe end
advance(20)
assert(W.batchAction(final(robe)).kind=="busy","a long active craft cannot time out")
UnitCastingInfo=nil
local previousNote,warning=W.note
W.note=function(text) warning=text end
success("slow-robe",robe)
settle()
assert(W.db.plan[robe]==2,"in-place additions survive while the original craft still gets credit")
advance(3)
assert(W.batchAction(final(robe)).kind~="busy" and warning and warning:find("Check your bags",1,true),
    "missing inventory releases the batch with a warning")
W.note=previousNote

-- Compare costs can choose a purchase for the same item. A final cast
-- would pay off the explicit goal and reduce the shopping list as well.
W.db.makeIntermediates=false
W.db.plan={[bolt]=1,[robe]=1}
bags[linen],bags[thread],bags[cloth]=2,1,3
W.saveCheck(cloth,{5,20})
W.saveCheck(linen,{50,30})
local _,shopping,_,_,_,steps=W.plan()
local hints=W.batchRequirements(steps,shopping)
local plan=W.plan
W.plan=function() error("the periodic UI check must reuse the drawn plan") end
local allowed=W.batchAction(final(bolt),hints)
W.plan=plan
assert(allowed.kind=="craft","already covered ingredients allow the explicit goal")
bags[cloth]=1
local before=#requests
W.startBatch(final(bolt),allowed)
assert(#requests==before,"click rechecks stock even if the goal itself is unchanged")
local missing=W.batchAction(final(bolt))
assert(missing.kind=="blocked" and missing.hint:find("2",1,true),"obtain two missing bolts first")
bags[cloth]=3
press(final(bolt),1)
success("extra-bolt",bolt)
bags[linen],bags[cloth]=0,4
settle()
press(final(robe),1)
success("finished-robe",robe)
bags[cloth],bags[thread]=1,0
bags[W.byID[robe].item]=1
settle()
assert(not next(W.db.plan) and bags[cloth]==1,"final bolt survives crafting the robe")

-- A transmute and a smelt both make Gold Bars. Only the transmute is
-- scheduled for the Golden Skeleton Key, but the smelt must wait too.
job,W.activeJob="Mining","Mining"
W.db.makeIntermediates=true
W.db.known={[11479]=true,[3308]=true,[19667]=true}
W.db.plan={[3308]=1,[19667]=1}
bags[2776],bags[3575],bags[3486]=1,1,1
W.invalidate()
local _,_,_,_,_,goldParts=W.plan()
assert(goldParts[1].recipe.id==11479)
assert(W.batchAction(final(3308)).kind=="blocked","alternate producer cannot spend the same stock twice")
bags[3577]=1
preview(final(3308),1)
job,W.activeJob="Tailoring","Tailoring"
W.db.known={[robe]=true}
W.db.plan={[robe]=2}
bags[cloth],bags[thread]=3,1
W.invalidate()
api.CraftRecipe=function() error("client refused") end
W.startBatch(final(robe),preview(final(robe),1))
preview(final(robe),1)
assert(W.db.plan[robe]==2,"client errors cannot mark anything crafted")
print("Passed single-click crafting, batch limits and queue ownership checks.")
