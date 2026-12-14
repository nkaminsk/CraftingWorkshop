-- Manual goals can precede a profession scan or a recipe unlock.
function GetProfessions() return 1,2 end
function GetProfessionInfo(i) return "Localized",0,300,300,0,0,i==1 and 171 or 182 end
local W=dofile("tests/client.lua")
local command=SlashCmdList.CRAFTINGWORKSHOP
local api=C_TradeSkillUI
local frost=W.byID[17575]
local dreamfoil=13463
local learned=false
local requests=0
function api.GetRecipeInfo(id)
    return {recipeID=id,learned=id~=frost.id or learned,craftable=true,canCreateMultiple=true}
end
function api.GetRecipeCooldown() end
function api.GetRecipeRequirements() return {} end
function api.GetCraftableCount() return 10 end
function api.CraftRecipe(id,times)
    requests=requests+1
    assert(learned and id==frost.id and times==2)
end
local function item(rows,id)
    for _,row in ipairs(rows) do if row.item==id then return row end end
end

W.changePlan(999999,1)
assert(not next(W.db.plan),"only catalog entries can be planned")
command(frost.name)
assert(W.status(frost)=="Unchecked")
find("Add to plan","Button"):click()
assert(W.db.plan[frost.id]==1 and not W.learned(frost))
local unchecked=W.batchAction({recipe=frost,times=1,final=true})
assert(unchecked.kind=="blocked" and unchecked.hint:find("Open Alchemy",1,true),"check the profession before assuming a recipe is missing")
send("TRADE_SKILL_SHOW")
advance(.3)
assert(W.status(frost)=="Unlearned" and W.db.plan[frost.id]==1)
find("Add to plan","Button"):click()
command("plan")
local row=find("Remove","Button").parent
assert(row.entry==frost and row.more.enabled)
row.more:click()
assert(W.db.plan[frost.id]==3)
W.changePlan(frost.id,-1)
local queue,shopping,_,_,goals,parts=W.plan(true)
assert(#queue==1 and #parts==0 and #shopping==#frost.mats)
assert(not item(goals,frost.scroll),"a one-time recipe unlock is not a repeated reagent")
for _,mat in ipairs(frost.mats) do
    assert(item(goals,mat[1]).goal==2*mat[2])
    assert(item(shopping,mat[1]).count==2*mat[2])
end
if not W.db.tracker.enabled then command("track") end
W.frame:Hide()
assert(W.trackerFrame:IsVisible() and item(W.trackerFrame.items,dreamfoil).missing==2)
bags[dreamfoil]=1
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(item(W.trackerFrame.items,dreamfoil).missing==1,"pickups count for unlearned goals")
for _,mat in ipairs(frost.mats) do bags[mat[1]]=2*mat[2] end
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(item(W.trackerFrame.items,dreamfoil).missing==0)
command("steps")
local step=W.orderedSteps(queue,parts)[1]
assert(not find("Create 0 of 2","Button").enabled and not find("Profession","Button").enabled)
local unavailable=W.batchAction(step)
assert(unavailable.kind=="blocked" and unavailable.hint:find("Learn this recipe",1,true),"complete supplies cannot unlock a recipe")
learned=true
send("NEW_RECIPE_LEARNED",frost.id)
advance(.3)
local ready=W.batchAction(step)
assert(ready.kind=="craft" and ready.count==2 and requests==0,"learning updates the plan without crafting")
learned=false
W.startBatch(step,ready)
assert(requests==0,"a stale action cannot bypass the live profession")
learned=true
W.refresh()
find("Create all (2)","Button"):click()
assert(requests==1,"the player can craft the original goal once learned")

-- Prepare a future Engineering goal with one known subcraft. The
-- modulator remains a shopping goal until its recipe is learned.
CraftingWorkshopDB=nil
function GetProfessionInfo(i) return "Localized",0,75,75,0,0,i==1 and 202 or 186 end
W=dofile("tests/client.lua")
W.db.makeIntermediates=true
W.db.known[3922]=true
W.changePlan(3928,2)
queue,shopping,_,_,goals,parts=W.plan(true)
assert(#parts==1 and parts[1].recipe.id==3922 and parts[1].times==2)
assert(item(shopping,4363).count==2 and item(shopping,2840).count==4)
assert(W.batchAction(W.orderedSteps(queue,parts)[2]).kind=="blocked")
send("NEW_RECIPE_LEARNED",3926)
queue,shopping,_,_,goals,parts=W.plan(true)
assert(#parts==2 and parts[1].recipe.id==3922 and parts[1].times==6)
assert(parts[2].recipe.id==3926 and parts[2].times==2 and not item(shopping,4363))
assert(item(goals,2840).goal==10 and W.db.plan[3928]==2 and not W.learned(queue[1]))
assert(W.batchAction(W.orderedSteps(queue,parts)[3]).kind=="blocked")
print("Passed unlearned planning, live tracking, learned subcraft and creation checks.")
