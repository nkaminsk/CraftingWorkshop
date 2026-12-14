local ctx=dofile("tests/ui-sample.lua")
local W=ctx.W
local command=SlashCmdList.CRAFTINGWORKSHOP
local function click(label) find(label,"Button"):click() end
local function has(label) return pcall(find,label,"label") end
W.db.studied={Mining=true,Engineering=true}
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.plan={[3928]=2}
bags[2770],bags[2589],bags[774]=7,4,4
W.invalidate()
command("steps")
assert(W.frame.selectedTab==2)
click("Make my own")
assert(W.db.makeIntermediates and has("Smelt Copper"))
local first=find("Handful of Copper Bolts","label").parent.parent.rows[1]
assert(first.entry.times==10 and first.entry.recipe.job=="Mining" and first.selection:IsShown())
local create=find("Create 0 of 10","Button")
assert(not create.enabled and has("Use Profession to craft in WoW."))
assert(W.portraitJob=="Mining" and W.portraitTexture=="Interface\\Icons\\Trade_Mining")
local bolts=find("Handful of Copper Bolts","label").parent
assert(bolts.entry.times==6 and bolts.entry.index==2)
click("Profession")
assert(opened==2657)
bolts:click()
assert(W.portraitJob=="Engineering","step click follows the selected profession")
send("OPEN_RECIPE_RESPONSE",2657)
assert(W.frame:IsShown(),"ignore handoff after selecting a different step")
assert(has("Step 1  ·  Smelt Copper"))
local bar=find("Copper Bar","label").parent
bar:click()
assert(W.portraitJob=="Mining","input shortcut restores the intermediate's profession")
assert(first.selection:IsVisible(),"jump from input back to the earlier step")
click("Profession")
send("OPEN_RECIPE_RESPONSE",2657)
assert(not W.frame:IsShown(),"matching step hands off to the profession")
command("steps")
click("Shopping list")
assert(materialButton(2770).count:GetText()=="3")
click("Turn tracker on")
W.frame:Hide()
local overlay=W.trackerFrame
assert(overlay.nextCraft:IsVisible())
overlay.nextCraft:click()
assert(W.frame.selectedTab==2 and first.selection:IsVisible())
click("View recipe")
assert(W.db.selected==2657 and W.frame.selectedTab==1)
command("steps")
bags[2840]=10
send("BAG_UPDATE_DELAYED")
advance(.4)
assert(not has("Smelt Copper"))
assert(has("Handful of Copper Bolts"))
click("Tracker items")
assert(has("Copper Bar"))
click("Shopping list")
W.db.plan={}
command("steps")
assert(not pcall(find,"View recipe","Button"))
assert(not pcall(find,"Create all","Button"))
assert(not create:IsVisible(),"an empty order hides the batch control")

-- Open the profession in place, then explicitly request a batch. Neither
-- the profession response nor a bag refresh can initiate a second request.
local api=C_TradeSkillUI
local requests=0
api.CraftRecipe=function(id,count)
    requests=requests+1
    assert(id==2657 and count==10)
end
api.GetBaseProfessionInfo=function() return {professionID=186,professionName="Mining"} end
api.GetAllRecipeIDs=function() return {2657} end
api.GetRecipeInfo=function(id)
    return {recipeID=id,craftable=true,learned=true,canCreateMultiple=true}
end
local baseSchematic=api.GetRecipeSchematic
api.GetRecipeSchematic=function()
    return {recipeID=2657,recipeType=1,outputItemID=2840,quantityMin=1,quantityMax=1,
        reagentSlotSchematics={{required=true,quantityRequired=1,reagents={{itemID=2770}}}}}
end
local atForge=true
api.GetRecipeRequirements=function() return {{met=atForge,name="Forge"}} end
api.GetRecipeCooldown=function() end
api.GetCraftableCount=function() return bags[2770] end
bags[2840],bags[2770]=0,15
W.db.plan={[3928]=2}
command("steps")
opened=nil
assert(find("Create 0 of 10","Button")==create and not create.enabled and not pcall(find,"Open Mining","Button"))
assert(has("Click Profession below to open Mining."))
click("Profession")
assert(opened==2657 and requests==0)
send("TRADE_SKILL_SHOW")
send("OPEN_RECIPE_RESPONSE",2657)
advance(.3)
assert(W.frame:IsShown() and first.selection:IsVisible() and requests==0)
local order=create:GetParent():GetParent()
atForge=false
order:GetScript("OnUpdate")(order,.51)
assert(find("Create 0 of 10","Button")==create and not create.enabled and has("Requires Forge."))
atForge=true
order:GetScript("OnUpdate")(order,.51)
assert(find("Create all (10)","Button")==create and create.enabled and requests==0)
bags[2770]=0
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(find("Create 0 of 10","Button")==create and not create.enabled)
assert(has("Need Copper Ore in your bags."))
bags[2770]=7
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(find("Create 7 of 10","Button")==create and create.enabled)
bags[2770]=15
send("BAG_UPDATE_DELAYED")
advance(.3)
click("Create all (10)")
assert(requests==1 and not find("Crafting…","Button").enabled)
for i=1,10 do send("UNIT_SPELLCAST_SUCCEEDED","player","smelt-"..i,2657) end
bags[2770],bags[2840]=5,10
send("BAG_UPDATE_DELAYED")
advance(1)
assert(first.entry.recipe.id==3922 and first.selection:IsVisible())
assert(find("Create 0 of 6","Button")==create and not create.enabled and requests==1)
assert(has("Click Profession below to open Engineering.") and not pcall(find,"Open Engineering","Button"))
click("Profession")
assert(opened==3922 and requests==1)
api.GetBaseProfessionInfo=function() return {professionID=202,professionName="Engineering"} end
api.GetAllRecipeIDs=function() return {3922,3926,3928} end
api.GetRecipeSchematic=baseSchematic
api.GetCraftableCount=function() return bags[2840] end
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
send("OPEN_RECIPE_RESPONSE",3922)
advance(.4)
assert(W.frame:IsShown() and first.entry.recipe.id==3922 and first.selection:IsVisible())
assert(find("Create all (6)","Button")==create and create.enabled and requests==1)
assert(W.db.plan[3928]==2 and not W.db.plan[2657])
click("Profession")
send("OPEN_RECIPE_RESPONSE",3922)
assert(not W.frame:IsShown() and requests==1,"an already open profession supports manual crafting")
print("Passed craft step, source navigation, and tracker integration checks.")
