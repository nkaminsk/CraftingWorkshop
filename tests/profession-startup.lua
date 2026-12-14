-- Forever may reuse an already selected profession without casting its
-- spell. In this path the visible page, not TRADE_SKILL_SHOW, starts a read.
local W=dofile("tests/client.lua")
local page=CreateFrame("Frame",nil,ProfessionsFrame)
ProfessionsFrame.CraftingPage=page
local list=CreateFrame("Frame",nil,page)
page.RecipeList=list
list.ScrollBox=CreateFrame("Frame",nil,list)
local box=list.ScrollBox
-- The list can exist before the full crafting form. A partial attachment
-- should leave the shortcut usable and allow the next event to finish.
send("ADDON_LOADED","Blizzard_Professions")
assert(find("Workshop","Button") and not pcall(find,"Track in plan","Button"))
local form=CreateFrame("Frame",nil,page)
page.SchematicForm=form
function form:GetRecipeInfo() return {recipeID=7837,learned=true} end
function form:Init() end
function hooksecurefunc(object,name,hook)
    local original=object[name]
    object[name]=function(...) original(...) hook(...) end
end
send("PLAYER_ENTERING_WORLD")
advance(.4)
assert(W.atProfession and W.activeJob=="Alchemy","recognize already open crafting page")
local button=find("Track in plan","Button")
assert(find("Workshop","Button") and not W.frame)
send("TRADE_SKILL_CLOSE")
box:Hide()
box:Show()
box:Hide()
advance(.5)
assert(not button:IsVisible() and not W.atProfession and not W.activeJob)
local ready=false
C_TradeSkillUI.IsTradeSkillReady=function() return ready end
box:Show()
advance(.4)
assert(not W.atProfession)
ready=true
advance(.6)
assert(W.atProfession and W.activeJob=="Alchemy" and button:IsVisible())
send("TRADE_SKILL_CLOSE")
send("TRADE_SKILL_LIST_UPDATE")
send("TRADE_SKILL_CLOSE")
advance(.5)
assert(not W.atProfession,"pending update revived a closed profession")
box:Hide()
ProfessionsFrame.BookPage=CreateFrame("Frame",nil,ProfessionsFrame)
box:Show()
advance(.5)
assert(not W.atProfession and not button:IsVisible(),"suppress tracking on the profession overview")
ProfessionsFrame.BookPage:Hide()
box:Hide()
box:Show()
advance(.4)
assert(button:IsVisible())
InputUtil={IsGamepadUIEnabled=function() return true end}
send("INPUT_DEVICE_INTERFACE_TRANSITION")
assert(not button:IsVisible())
InputUtil=nil
send("INPUT_DEVICE_INTERFACE_TRANSITION")
assert(button:IsVisible())
print("Passed profession startup, delayed data, canceled reads and overview visibility.")
