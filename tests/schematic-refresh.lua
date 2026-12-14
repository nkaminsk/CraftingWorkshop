-- Live inputs can finish loading after the output and after other recipes.
local ready,build=false,"71346"
function GetBuildInfo() return "1.60.1",build end
function GetProfessions() if ready then return 1 end end
function GetProfessionInfo() return "Alchemy",0,182,300,0,0,171 end
local id,oil=1250790,7837
local weed,tears,vial=8839,8836,8925
CraftingWorkshopDB={studied={Alchemy=true},known={[id]=true},reagentBuild=build,
    reagentCounts={[id]={[weed]=3,[tears]=2,[vial]=1}},yields={[id]=2},
    plan={[id]=2},tracker={enabled=true}}
local W=dofile("tests/client.lua")
local api,r=C_TradeSkillUI,W.byID[id]
local function event(name) send(name) advance(.6) end
assert(not W.learned(r),"saved recipes do not authorize crafting while slots load")
ready=true
event("SKILL_LINES_CHANGED")
assert(W.learned(r) and r.mats[1][2]==3 and W.db.reagentCounts[id],"lost quantities during login")
assert(W.yield(r)==2)
W.saveBrowseSnapshot({[weed]=100,[tears]=10,[vial]=1,[r.item]=600},4)
assert(W.evaluate(r).cost==160.5,"divide total cost by the restored output count")

local reads,oilReads,learned=0,0,true
local schema=sampleSchematic(id,1)
schema.reagentSlotSchematics={}
function api.GetAllRecipeIDs() return {id,oil} end
function api.GetRecipeInfo(spell) return {recipeID=spell,learned=spell==oil or learned} end
function api.GetRecipeSchematic(spell)
    if spell==oil then oilReads=oilReads+1 return sampleSchematic(oil) end
    reads=reads+1
    return schema
end
event("TRADE_SKILL_SHOW")
assert(reads==1 and W.yield(r)==1 and W.db.yields[id]==1)
assert(W.evaluate(r).cost==321,"keep last good quantities during partial reads")
schema=nil
advance(.6)
assert(reads==2 and W.db.yields[id]==1,"waiting for inputs must not unset a confirmed yield")
schema=sampleSchematic(id,1)
schema.reagentSlotSchematics[1].quantityRequired=4
schema.reagentSlotSchematics[2].quantityRequired=3
local vialSlot=schema.reagentSlotSchematics[3]
schema.reagentSlotSchematics[3]=nil
advance(.6)
assert(reads==3 and W.evaluate(r).cost==321,"never apply only part of a recipe")
schema.reagentSlotSchematics[3]=vialSlot
advance(.6)
assert(reads==4 and W.evaluate(r).profit==139)
local function check(list,field)
    local totals={}
    for _,item in ipairs(list) do totals[item.item]=item[field] end
    assert(totals[weed]==8 and totals[tears]==6 and totals[vial]==2)
end
local _,shopping=W.plan()
check(shopping,"count")
check(W.trackerFrame.items,"goal")
event("TRADE_SKILL_LIST_UPDATE")
assert(reads==4 and oilReads==1,"do not poll completed recipes")

-- Choices are not transient, even when the rest of the recipe looks normal.
schema.reagentSlotSchematics[1].reagents[2]={itemID=6359}
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
event("TRADE_SKILL_LIST_UPDATE")
assert(reads==5 and oilReads==2,"do not retry unsupported ingredients")
schema.reagentSlotSchematics=nil
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
for i=1,9 do advance(.6) end
assert(reads==10 and oilReads==3 and W.db.yields[id]==1,"bound retries to four additional reads")
schema=sampleSchematic(id,2)
event("TRADE_SKILL_LIST_UPDATE")
assert(W.yield(r)==2 and reads==11,"a late event can complete an unfinished read")

-- An actual free cast must not replace normal costs. An unreadable cost
-- flag, on the other hand, is another partial read.
schema.reagentSlotSchematics[1].quantityRequired=5
function api.HasNoReagentCost() return true end
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
advance(.6)
assert(reads==12 and r.mats[1][2]==4)
function api.HasNoReagentCost() error("recipe data unavailable") end
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
assert(reads==13 and r.mats[1][2]==4 and W.db.yields[id]==2)
function api.HasNoReagentCost() return false end
advance(.6)
assert(reads==14 and r.mats[1][2]==5,"retry a failed reagent cost query")

learned=false
event("TRADE_SKILL_LIST_UPDATE")
assert(W.yield(r)==r.yield and not W.db.reagentCounts[id],"forget both quantities when unlearned")
learned=true
event("TRADE_SKILL_LIST_UPDATE")
assert(W.yield(r)==2)
event("TRADE_SKILL_CLOSE")
build="71347"
W.init()
assert(W.yield(r)==r.yield and not W.db.reagentCounts[id],"expire both quantities across builds")
event("TRADE_SKILL_SHOW")
assert(W.yield(r)==2)
event("TRADE_SKILL_CLOSE")
function IsPlayerSpell(spell) return spell~=id end
event("SKILL_LINES_CHANGED")
assert(W.yield(r)==r.yield and not W.db.reagentCounts[id],"forget both quantities on spellbook removal")
print("Passed delayed profession slots, late costs, bounded retries and live yield expiration.")
