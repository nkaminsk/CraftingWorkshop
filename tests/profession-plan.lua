-- Mirror Blizzard's schematic selection, including clearing the selection
-- when the profession switches. No active Workshop window is needed.
local W=dofile("tests/client.lua")
local api=C_TradeSkillUI
local page=CreateFrame("Frame",nil,ProfessionsFrame)
ProfessionsFrame.CraftingPage=page
local list=CreateFrame("Frame",nil,page)
page.RecipeList=list
list.SearchBox=CreateFrame("EditBox",nil,list)
list.FilterDropdown=CreateFrame("DropdownButton",nil,list)
local box=CreateFrame("Frame",nil,list)
list.ScrollBox=box
-- Leave the native list alone if the client lacks the scroll box API.
local function forbidden() error("Workshop changed the native recipe list") end
Menu={ModifyMenu=forbidden}
ScrollUtil={AddInitializedFrameCallback=forbidden}
box.ForEachFrame,box.SetDataProvider,box.RegisterCallback=forbidden,forbidden,forbidden
local alpha=1
function box:GetAlpha() return alpha end
local form=CreateFrame("Frame",nil,page)
page.SchematicForm=form
function form:GetRecipeInfo() return self.currentRecipeInfo end
function form:Init(info) self.currentRecipeInfo=info end
local function selectRecipe(id) form:Init(id and {recipeID=id}) end
local localCraft=true
Professions={InLocalCraftingMode=function() return localCraft end}
function hooksecurefunc(object,name,hook)
    local original=object[name]
    object[name]=function(...) original(...) hook(...) end
end
local id,other=7837,1250790
selectRecipe(id)
ProfPlannerToggleButton=CreateFrame("Button","ProfPlannerToggleButton",ProfessionsFrame)
ProfPlannerToggleButton:SetSize(96,22)
ProfPlannerToggleButton:SetPoint("TOPRIGHT",ProfessionsFrame,"BOTTOMRIGHT",0,-2)
local plannerAnchor=ProfPlannerToggleButton.anchorArgs
box:Hide()
send("ADDON_LOADED","Blizzard_Professions")
for _,child in ipairs(page.children) do
    if child.kind=="Button" or child.kind=="label" then
        assert(not child:IsVisible(),"no extra controls on the minimized page")
    end
end
box:Show()
local button=find("Track in plan","Button")
assert(button and not W.frame and not W.db.tracker.enabled)
assert(#page.children==3 and #list.children==3 and #box.children==0,"added a recipe list or price label")
assert(not list.SearchBox:GetScript("OnTextChanged") and not list.FilterDropdown:GetScript("OnShow"))
assert(not W.professionCatalog)
-- ProfPlanner anchors a 96px button to the lower right and may widen it
-- for localized clients. Check the book and crafting page widths.
local shortcut=find("Workshop","Button")
local anchor=shortcut.anchorArgs
assert(anchor[1]=="TOP" and anchor[2]==ProfessionsFrame and anchor[3]=="BOTTOM")
local track=button.anchorArgs
assert(track[1]=="RIGHT" and track[2]==shortcut and track[3]=="LEFT")
for _,width in ipairs({673,782}) do
    local center=width/2+anchor[4]
    local left=center-shortcut:GetWidth()/2+track[4]-button:GetWidth()
    local right=center+shortcut:GetWidth()/2
    assert(left>=8 and right+8<=width-192,"leave room for ProfPlanner")
    assert(math.abs(left+right-width)<1,"center the Workshop pair")
end
assert(ProfPlannerToggleButton.anchorArgs==plannerAnchor and ProfPlannerToggleButton:IsVisible())
alpha=0
selectRecipe(id)
assert(not button:IsVisible() and shortcut:IsVisible(),"a hidden native list cannot confirm a selection")
alpha=1
selectRecipe(id)
local originalBase=api.GetBaseProfessionInfo
function api.GetBaseProfessionInfo() return {professionID=197} end
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
assert(not button:IsVisible(),"a stale Alchemy form must lose its tracking action on a switch to Tailoring")
button:GetScript("OnClick")(button,"LeftButton")
assert(not W.db.plan[id],"a late click must not add the old recipe")
api.GetBaseProfessionInfo=originalBase
function ProfessionsFrame:GetEffectiveAlpha() return 0 end
selectRecipe(id)
assert(not button:IsVisible(),"a replacement profession window has hidden the Blizzard parent")
ProfessionsFrame.GetEffectiveAlpha=nil
selectRecipe(id)
button:click()
assert(W.db.tracker.enabled and W.trackerFrame:IsVisible() and W.db.plan[id]==1)
assert(button:GetText()=="Remove from plan","button must follow plan changes even without a new scan")
local down=button:GetScript("OnMouseDown")
down(button,"LeftButton")
selectRecipe(other)
button:click()
assert(W.db.plan[id]==1 and not W.db.plan[other],"selection changed mid-click")
button.scripts.OnEnter(button)
assert(GameTooltip:IsOwned(button) and GameTooltip:IsShown())
selectRecipe(id)
assert(not GameTooltip:IsShown() or GameTooltip:GetText()==W.byID[id].name,"do not show the previous recipe's action")
down(button,"LeftButton")
W.changePlan(id,3)
button:click()
assert(not W.frame and W.db.plan[id]==4,"quantity changed mid-click")
assert(button:GetText()=="In plan (4) · Open")
button:click()
assert(W.db.plan[id]==4 and W.frame.selectedTab==2,"open larger goals without changing them")
W.frame:Hide()
W.toggleTracker()
assert(button:GetText()=="Show on tracker")
button:click()
assert(W.db.plan[id]==4 and W.db.tracker.enabled)
W.changePlan(id,-3)
assert(button:GetText()=="Remove from plan")
button:click()
assert(not W.db.plan[id] and not W.trackerFrame:IsVisible())
-- Old exclusions can hide every ingredient of a new or restored goal.
W.changePlan(other,1)
local unrelated=W.byID[other].mats[1][1]
W.setTracked(unrelated,false)
for _,mat in ipairs(W.byID[id].mats) do W.setTracked(mat[1],false) end
button:click()
assert(W.db.plan[id]==1 and W.db.tracker.hidden[unrelated])
for _,mat in ipairs(W.byID[id].mats) do assert(not W.db.tracker.hidden[mat[1]],"reveal newly tracked materials") end
W.changePlan(other,-1)
for _,mat in ipairs(W.byID[id].mats) do W.setTracked(mat[1],false) end
assert(W.db.tracker.enabled,"all rows hidden while still enabled")
assert(not W.trackerFrame:IsVisible() and button:GetText()=="Show on tracker")
button:click()
assert(W.trackerFrame:IsVisible() and W.db.plan[id]==1,"Show on tracker restores a hidden recipe")
button:click()
assert(not W.db.plan[id])
-- Recover a nested route, including the ore used to make the metal.
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.makeIntermediates=true
function api.GetBaseProfessionInfo() return {professionID=202} end
selectRecipe(3928)
button:click()
local keys={}
for _,entry in ipairs(W.trackerFrame.items) do keys[W.trackingKey(entry)]=true end
assert(keys[2770] and keys[2589] and keys["make:2657"])
for key in pairs(keys) do W.setTracked(key,false) end
W.setTracked(13463,false)
assert(button:GetText()=="Show on tracker")
button:click()
for key in pairs(keys) do assert(not W.db.tracker.hidden[key],"hidden input "..key) end
assert(W.db.tracker.hidden[13463],"unrelated item should stay hidden")
button:click()
W.db.makeIntermediates=false
api.GetBaseProfessionInfo=originalBase
-- The selected goal can be off the current page and have several crafts.
local count=0
for _,r in ipairs(W.recipes) do
    if r.job=="Alchemy" and count<12 then W.db.plan[r.id]=3 count=count+1 end
end
W.refresh()
local queue=W.plan()
selectRecipe(queue[1].id)
button:click()
local list=find(queue[1].name,"label").parent.parent
assert(list.rows[1].selection:IsVisible())
W.frame:Hide()
selectRecipe(queue[12].id)
button:click()
assert(list.offset==5 and list.rows[7].selection:IsVisible() and list.rows[7].entry==queue[12],
    "open and highlight the selected goal")
list:scroll(-100)
W.refresh()
assert(list.offset==0,"manual scrolling still works")
W.db.plan={}
W.frame:Hide()
W.refresh()
selectRecipe()
assert(not button:IsVisible())
selectRecipe(123456789)
assert(not button:IsVisible())
localCraft=false
selectRecipe(id)
assert(not button:IsVisible())
localCraft=true
selectRecipe(id)
assert(button:IsVisible())
button:click()
-- A goal cannot be detached while a Workshop craft is being confirmed.
W.atProfession,W.activeJob=true,"Alchemy"
W.db.known[id]=true
local r=W.byID[id]
for _,mat in ipairs(r.mats) do bags[mat[1]]=mat[2] end
function api.GetRecipeInfo(spell) return {recipeID=spell,learned=true,craftable=true,canCreateMultiple=true} end
function api.GetRecipeRequirements() return {} end
function api.GetRecipeCooldown() end
function api.GetCraftableCount() return 1 end
function api.CraftRecipe() end
local step={recipe=r,times=1,final=true}
local action=W.batchAction(step)
assert(action.kind=="craft",action.hint)
down(button,"LeftButton")
W.startBatch(step,action)
assert(not button.enabled and W.batchAction(nil).kind=="busy")
button:GetScript("OnClick")(button,"LeftButton")
assert(W.db.plan[id]==1)
send("UNIT_SPELLCAST_FAILED","player","failed",id)
advance(1)
assert(button.enabled)
-- Conflicting addons can replace the native selection.
AuctionMaster={}
send("ADDON_LOADED","AuctionMaster")
assert(not button:IsVisible() and shortcut:IsVisible() and W.db.plan[id]==1)
AuctionMaster=nil
selectRecipe(id)
assert(button:IsVisible())
ForeverRecipes={}
send("ADDON_LOADED","ForeverRecipes")
assert(not button:IsVisible() and W.db.plan[id]==1)
print("Passed native profession plan tracking, stale clicks, multi-craft goals and active batches.")
