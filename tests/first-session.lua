-- No saved state. Exercise the first profession scan through the actual events.
function GetProfessions() return 1,2 end
function GetProfessionInfo(i) return "Localized",0,300,300,0,0,i==1 and 171 or 182 end
assert(not CraftingWorkshopDB and not CraftingWorkshopScanDB)
local W=dofile("tests/client.lua")
local command=SlashCmdList.CRAFTINGWORKSHOP
local api=C_TradeSkillUI
local oil,fire,frost=W.byID[7837],W.byID[17574],W.byID[17575]
local bank,learned,reads={},{[oil.id]=true,[fire.id]=true},{}
local quantity=3
local function click(label) find(label,"Button"):click() end
function C_Item.GetItemCount(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
function api.GetRecipeInfo(id)
    return {recipeID=id,learned=learned[id]==true,craftable=true,canCreateMultiple=true}
end
function api.GetRecipeSchematic(id)
    reads[id]=(reads[id] or 0)+1
    if id==oil.id and reads[id]==1 then return nil end
    local n=id==oil.id and quantity or W.byID[id].yield
    return sampleSchematic(id,n)
end
function api.GetRecipeCooldown() end
function api.GetRecipeRequirements() return {} end
function api.GetCraftableCount() return 10 end
local requests=0
function api.CraftRecipe() requests=requests+1 end

send("PLAYER_ENTERING_WORLD")
command("")
assert(W.db.job=="Alchemy" and W.gatheringSkills.Herbalism)
assert(not next(W.db.plan) and not next(W.db.known) and not next(W.db.tracker.gathering))
send("TRADE_SKILL_SHOW")
advance(.3)
assert(W.learned(fire) and W.learned(oil) and W.status(frost)=="Unlearned")
assert(not W.db.yields[oil.id],"a missing schematic cannot confirm the batch size")
advance(.55)
assert(reads[oil.id]==2 and reads[fire.id]==1,"retry only the incomplete schematic")
assert(W.yield(oil)==3 and not next(W.db.plan),"live output updates without queueing a craft")
send("NEW_RECIPE_LEARNED",frost.id)
advance(.3)
assert(W.learned(frost),"an early stale list must not erase the learn event")
learned[frost.id]=true
advance(.55)
assert(W.learned(frost) and reads[frost.id]==1)
C_SpellBook={IsSpellKnown=function(id) return id~=frost.id end}
send("SKILL_LINES_CHANGED")
advance(.55)
assert(W.learned(frost),"the spellbook can lag behind the profession list")
C_SpellBook=nil

-- A later hotfix cannot silently multiply the output of the displayed batch.
bags[6359],bags[3371]=20,10
W.changePlan(oil.id,2)
assert(W.db.plan[oil.id]==2)
local step={recipe=oil,times=2,final=true}
local shown=W.batchAction(step)
assert(shown.kind=="craft" and shown.minimum==3)
quantity=4
W.startBatch(step,shown)
assert(requests==0 and W.batchAction(step).kind=="blocked","reject stale live yield")
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
advance(.4)
assert(W.batchAction(step).minimum==4 and W.yield(oil)==4)
W.startBatch(step,shown)
assert(requests==0,"a stale click before the repaint cannot submit a changed output")
W.changePlan(oil.id,-2)
send("TRADE_SKILL_CLOSE")

-- First herb acquisition, deposit, withdrawal, and use. All displays must
-- agree without opening a profession again or having any auction prices.
local herb=13463
command("Greater Fire Protection Potion")
click("Add to plan")
command("herbs Dreamfoil")
click("Add to tracker")
W.frame:Hide()
local function check(have,need,withdraw)
    for _,row in ipairs(W.trackerFrame.rows) do
        if row.entry and row.entry.item==herb then
            assert(row.entry.have==have and row.entry.missing==need and row.entry.withdraw==withdraw)
            return
        end
    end
    error("herb missing on first login")
end
check(0,1,0)
bags[herb]=1
send("BAG_UPDATE_DELAYED")
advance(.3)
check(1,0,0)
bank[herb],bags[herb]=1,0
send("BANKFRAME_OPENED")
send("PLAYERBANKSLOTS_CHANGED")
advance(.3)
check(1,0,1)
bank[herb],bags[herb]=0,1
send("BANKFRAME_CLOSED")
advance(.3)
check(1,0,0)
bags[herb]=0
send("BAG_UPDATE_DELAYED")
advance(.3)
check(0,1,0)
command("plan")
assert(materialButton(herb).entry.missing==1)

-- Two recipes for the same product must not share an output count.
local gold=W.byID[3308]
function GetProfessionInfo(i) return "Localized",0,300,300,0,0,i==1 and 186 or 202 end
function api.GetBaseProfessionInfo() return {professionID=186} end
function api.GetAllRecipeIDs() return {gold.id} end
learned[gold.id]=true
local attempts=0
function api.GetRecipeSchematic(id)
    attempts=attempts+1
    if attempts==1 then return {recipeID=11479,outputItemID=gold.item,quantityMin=2,quantityMax=2} end
    if attempts==2 then return {recipeID=id,outputItemID=gold.item,quantityMin=0,quantityMax=0} end
    return sampleSchematic(id,1)
end
send("TRADE_SKILL_SHOW")
advance(.3)
assert(not W.db.yields[gold.id],"discard data for a different spell that also produces Gold Bars")
advance(.55)
advance(.55)
assert(attempts==3 and W.db.yields[gold.id]==1)
function api.GetRecipeSchematic() attempts=attempts+1 end
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
for i=1,9 do advance(.55) end
assert(attempts==8,"an unavailable recipe cannot cause an endless rescan")
print("Passed first login, delayed profession data, live yield checks and first inventory updates.")
