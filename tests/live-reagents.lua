-- Exercise a future change to Greater Mageblood Elixir's required amounts.
-- The synthetic counts intentionally differ from the installed catalog.
local build="71346"
function GetBuildInfo() return "1.60.1",build end
local W=dofile("tests/client.lua")
local api=C_TradeSkillUI
local r=W.byID[1250790]
local weed,tears,vial=8839,8836,8925
local original=r.mats
local function amounts(a,b)
    assert(r.mats[1][1]==weed and r.mats[1][2]==a,"Blindweed count")
    assert(r.mats[2][1]==tears and r.mats[2][2]==b,"Arthas' Tears count")
    assert(r.mats[3][1]==vial and r.mats[3][2]==1,"Crystal Vial count")
end
local function slot(id,n)
    return {required=true,quantityRequired=n,reagentType=1,dataSlotType=1,
        reagents={{itemID=id}},variableQuantities={}}
end
local function schematic(a,b)
    return {recipeID=r.id,recipeType=1,outputItemID=r.item,quantityMin=1,quantityMax=1,
        reagentSlotSchematics={slot(tears,b),slot(vial,1),slot(weed,a)}}
end
local reads,casts,freeChecks,learned=0,0,0,true
local schema=schematic(4,3)
function api.GetAllRecipeIDs() return {r.id} end
function api.GetRecipeInfo(id)
    return {recipeID=id,learned=learned,craftable=true,canCreateMultiple=true}
end
function api.GetRecipeSchematic(id,recraft)
    assert(id==r.id and not recraft)
    reads=reads+1
    return schema
end
function api.GetRecipeRequirements() return {} end
function api.GetRecipeCooldown() end
function api.GetCraftableCount() return 20 end
function api.CraftRecipe() casts=casts+1 end
function api.HasNoReagentCost() freeChecks=freeChecks+1 return false end

W.db.plan={[r.id]=2}
W.saveCheck(weed,{100,100})
W.saveCheck(tears,{10,100})
W.saveCheck(vial,{1,100})
local function event(name)
    send(name)
    advance(.6)
end
event("TRADE_SKILL_SHOW")
amounts(4,3)
assert(W.reagentsRevision and W.evaluate(r).cost==431)
local guide=W.createFieldGuide(UIParent,function() end)
guide:selectMethod("Herbalism","Blindweed")
assert(guide.recipes.data[1].recipe==r and guide.recipes.data[1].quantity==4)
local revision=W.reagentsRevision
local cached=W.values
event("TRADE_SKILL_LIST_UPDATE")
assert(reads==1 and W.values==cached,"routine updates reuse verified inputs")
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
assert(reads==2 and W.reagentsRevision==revision and W.values==cached)
assert(freeChecks==1,"ordinary matching reads avoid extra live calls")

bags[weed],bags[tears],bags[vial]=20,20,20
local step={recipe=r,times=2,final=true}
local prior=W.batchAction(step)
assert(prior.kind=="craft" and prior.count==2)
W.openCraftOrder()
local create=find("Create all (2)","Button")
create:GetScript("OnMouseDown")(create,"LeftButton")
schema=schematic(1,2)
schema.reagentSlotSchematics[4]={required=false,reagents={{itemID=1}},quantityRequired=1}
assert(W.batchAction(step).kind=="blocked","reject unsynchronized live counts")
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
amounts(1,2)
guide:draw()
assert(guide.recipes.data[1].quantity==1,"refresh cached Gathering uses")
assert(W.reagentsRevision>revision and W.evaluate(r).cost==121,"refresh cached input order and costs")
assert(W.batchAction(step).count==2)
assert(find("Create all (2)","Button")==create)
create:click()
assert(casts==0,"the ingredients changed while the player held Create")
W.frame:Hide()
W.startBatch(step,prior)
assert(casts==0,"the stale action had different material costs")
bags[weed],bags[tears],bags[vial]=1,2,1
assert(W.matches(r,"In bags"))
local _,shopping,_,_,targets=W.plan(true)
local function check(list,field)
    local byItem={}
    for _,item in ipairs(list) do byItem[item.item]=item[field] end
    assert(byItem[weed]==1 and byItem[tears]==2 and byItem[vial]==1)
end
check(shopping,"count")
check(targets,"missing")

-- Ignore incomplete reads, different items, non-item recipes, choices,
-- currencies, temporary free crafts and invalid counts as a whole.
revision=W.reagentsRevision
local function rejected(edit)
    schema=schematic(7,5)
    edit(schema,schema.reagentSlotSchematics,schema.reagentSlotSchematics[1])
    W.scanProfession()
    amounts(1,2)
    assert(W.reagentsRevision==revision)
end
rejected(function(s) s.recipeID=7837 end)
rejected(function(s) s.recipeID=nil end)
rejected(function(s) s.outputItemID=6371 end)
rejected(function(s) s.quantityMax=math.huge end)
rejected(function(s) s.isRecraft=true end)
rejected(function(s) s.recipeType=3 end)
rejected(function(s) s.reagentSlotSchematics=nil end)
rejected(function(_,slots) slots[2]=nil end)
rejected(function(_,slots) slots[4]=slot(weed,1) end)
rejected(function(_,slots) slots[4]=slot(6359,1) end)
rejected(function(_,_,s) s.reagents[1]={itemID=6359} end)
rejected(function(_,_,s) s.reagents[1]={currencyID=10} end)
rejected(function(_,_,s) s.reagents[2]={itemID=6359} end)
rejected(function(_,_,s) s.variableQuantities={{quantity=2,reagent={itemID=tears}}} end)
rejected(function(_,_,s) s.required=false end)
rejected(function(_,_,s) s.reagentType=2 end)
rejected(function(_,_,s) s.dataSlotType=3 end)
rejected(function(_,_,s) s.hiddenInCraftingForm=true end)
for _,n in ipairs({0,-1,1.5,math.huge,"5"}) do
    rejected(function(_,_,s) s.quantityRequired=n end)
end
function api.HasNoReagentCost() return true end
rejected(function() end)
function api.HasNoReagentCost() return false end
function api.IsTradeSkillLinked() return true end
rejected(function() end)
function api.IsTradeSkillLinked() return false end

-- Corrections are per character. Never share a mutated catalog or trust a
-- broken saved input set, even if its recipe ID is still in the catalog.
event("TRADE_SKILL_CLOSE")
local character=CraftingWorkshopDB
CraftingWorkshopDB=nil
W.init()
assert(r.mats==original and not next(W.db.reagentCounts))
CraftingWorkshopDB=character
W.init()
amounts(1,2)
W.db.reagentCounts[r.id][tears]=-1
W.init()
assert(r.mats==original and not W.db.reagentCounts[r.id])
schema=schematic(4,3)
event("TRADE_SKILL_SHOW")
amounts(4,3)
schema=schematic(original[1][2],original[2][2])
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
assert(r.mats==original and not W.db.reagentCounts[r.id],"revert to catalog after matching read")
schema=schematic(4,3)
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
learned=false
event("TRADE_SKILL_LIST_UPDATE")
assert(r.mats==original and not W.db.reagentCounts[r.id],"forget corrections on unlearning")
learned=true
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
amounts(4,3)
build="71347"
W.init()
assert(r.mats==original and not W.db.reagentCounts[r.id],"recheck corrections after a client update")
print("Passed live reagent checks, cached prices, planning, ingredient guards and character isolation.")
