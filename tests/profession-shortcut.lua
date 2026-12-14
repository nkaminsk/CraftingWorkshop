-- Forever's overview and individual crafting pages share ProfessionsFrame.
local W=dofile("tests/client.lua")
local function shortcut()
    local frame=ProfessionsFrame
    assert(#frame.children==1,"expected one shortcut on the first professions overview")
    local button=frame.children[1]
    assert(button:GetText()=="Workshop" and button:IsVisible())
    return button
end

-- The host already has a professions frame when Workshop loads.
local button=shortcut()
assert(not W.atProfession and not W.activeJob,"opening the book cannot select a profession")
button:click()
assert(W.frame:IsShown() and W.db.job==W.defaultJob)
button:click()
assert(not W.frame:IsShown())
ProfessionsFrame:Hide()
assert(not button:IsVisible())
ProfessionsFrame:Show()
send("TRADE_SKILL_SHOW")
advance(.6)
assert(shortcut()==button and W.activeJob=="Alchemy")
send("TRADE_SKILL_CLOSE")
assert(shortcut()==button)

-- Load the event handler without a professions frame, as on a fresh login.
-- Dispatch directly to this listener to isolate each simulated load order.
local function loadBeforeProfessions()
    ProfessionsFrame=nil
    local create=CreateFrame
    local listener=create("Frame")
    CreateFrame=function() return listener end
    local base=arg[1] or "build/CraftingWorkshop/"
    assert(loadfile(base.."Events.lua"))("CraftingWorkshop",W)
    CreateFrame=create
    local function fire(...)
        listener:GetScript("OnEvent")(listener,...)
    end
    fire("ADDON_LOADED","CraftingWorkshop")
    fire("PLAYER_LOGIN")
    ProfessionsFrame=create("Frame")
    ProfessionsFrame:Hide()
    return fire
end

local fire=loadBeforeProfessions()
fire("ADDON_LOADED","Blizzard_Professions")
ProfessionsFrame:Show()
button=shortcut()
assert(not W.atProfession)
fire("ADDON_LOADED","Blizzard_Professions")
fire("PLAYER_REGEN_ENABLED")
assert(shortcut()==button)

fire=loadBeforeProfessions()
InCombatLockdown=function() return true end
fire("ADDON_LOADED","Blizzard_Professions")
ProfessionsFrame:Show()
assert(#ProfessionsFrame.children==0,"defer attachment during combat")
InCombatLockdown=function() return false end
fire("PLAYER_REGEN_ENABLED")
assert(shortcut() and not W.atProfession)
print("Passed first professions overview, load order, combat and shortcut reuse.")
