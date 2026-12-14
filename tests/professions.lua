-- Start with this character's professions, keeping the catalog browsable.
local W=dofile("tests/client.lua")
assert(W.defaultJob=="Alchemy","offline fixture keeps the Alchemy fallback")
local slots = {[1]=171,[2]=182,[5]=356}
local icons = {[171]=100171,[182]=100182,[165]=100165,[393]=100393}
local methods=getmetatable(UIParent).__index
local updates=0
function methods:SetPortraitToAsset(texture)
    updates=updates+1
    self.portraitAsset=texture
end
local function portrait(job,texture)
    assert(W.portraitJob==job and W.portraitTexture==texture and W.frame.portraitAsset==texture,
        "expected portrait "..job..", got "..tostring(W.portraitJob).." / "..tostring(W.portraitTexture))
end
function GetProfessions() return 1,2,nil,nil,5 end
function GetProfessionInfo(i) return "Localized name",icons[slots[i]] or 0,1,75,0,0,slots[i] end
W.db.job="Blacksmithing"
W.db.studied.Blacksmithing=true
W.init()
assert(W.db.job=="Alchemy" and W.defaultJob=="Alchemy","saved browsing choice does not override login")
send("PLAYER_LOGIN")
SlashCmdList.CRAFTINGWORKSHOP("")
portrait("Alchemy",100171)
local before=updates
W.refresh()
assert(updates==before,"routine refresh leaves an unchanged portrait alone")
assert(W.db.job=="Alchemy" and W.visibleJob("Alchemy"))
assert(not W.visibleJob("Blacksmithing") and not W.visibleJob("Mining"))
local pick=find("Alchemy","DropdownButton")
assert(#W.jobOptions==#W.jobs and W.jobOptions[1]=="Alchemy")
for _,name in ipairs(W.jobs) do assert(pick.options[name],"missing "..name) end
assert(not pick.options[W.myJobs],"no redundant My professions for one skill")
SlashCmdList.CRAFTINGWORKSHOP("Copper Modulator")
assert(not pcall(find,"Copper Modulator","label"), "search respects character professions")
pick.options.Engineering()
portrait("Engineering","Interface\\Icons\\Trade_Engineering")
assert(W.db.job=="Engineering" and find("Copper Modulator","label"):IsVisible())
assert(pick:IsVisible() and pick:GetText()=="Engineering","picker stays available outside learned skills")
assert(not W.visibleJob("Engineering") and not W.guideJobs.Engineering,"browsing does not grant a skill")
assert(not W.db.known[W.db.selected] and not W.db.plan[W.db.selected])
assert(find("Add to plan","Button").enabled,"catalog recipes are available for planning")
local old=W.db.selected
W.db.known[old]=true
W.refresh()
assert(find("Add to plan","Button").enabled and not find("Profession","Button").enabled,
    "an old recipe scan cannot grant crafting rights during catalog browsing")
assert(not W.matches(W.byID[old],"Learned"))
W.db.known[old]=nil
send("SKILL_LINES_CHANGED")
advance(1)
assert(W.db.job=="Engineering","a skill-up preserves the current choice")
pick.options["All professions"]()
assert(#W.list("","name",true)==#W.recipes,"entire catalog available")
W.refreshJobs()
assert(W.db.job=="All professions","routine refresh preserves manual browsing")
W.frame:Hide()
W.show()
assert(W.db.job=="Alchemy" and pick:GetText()=="Alchemy","reopen defaults to the character")
portrait("Alchemy",100171)
W.openGuide("Herbalism")
portrait("Herbalism",100182)
find("Fishing","Button"):click()
portrait("Fishing","Interface\\Icons\\Trade_Fishing")
find("","EditBox"):SetText("no such fish")
portrait("Fishing","Interface\\Icons\\Trade_Fishing")
W.setTab(2)
portrait("Alchemy",100171)
W.setTab(1)
slots[1],slots[2]=165,393
GetProfessions=function() return 1,2 end
send("SKILL_LINES_CHANGED")
advance(1)
portrait("Leatherworking",100165)
W.openGuide("All")
portrait("Skinning",100393)
find("Browse all","Button"):click()
find("Herbalism","Button"):click()
portrait("Herbalism","Interface\\Icons\\Spell_Nature_NatureTouchGrow")
find("My skills","Button"):click()
portrait("Skinning",100393)
W.setTab(1)
portrait("Leatherworking",100165)
slots[1], slots[2] = 202, 186
send("SKILL_LINES_CHANGED")
advance(1)
assert(W.db.job==W.myJobs and W.defaultJob==W.myJobs,"changed skills select the new default")
assert(#W.jobOptions==#W.jobs+1 and W.jobOptions[1]==W.myJobs)
assert(W.jobOptions[2]=="Engineering" and W.jobOptions[3]=="Mining","own skills first")
assert(#W.list("","name",true)==#W.byJob.Engineering+#W.byJob.Mining)
SlashCmdList.CRAFTINGWORKSHOP("Copper Modulator")
portrait("Engineering","Interface\\Icons\\Trade_Engineering")
assert(pick==find("My professions","DropdownButton"))
assert(pick.options.Engineering and pick.options.Mining and pick.options.Alchemy)
assert(find("Copper Modulator","label"):IsVisible(),"search across the two professions")
pick.options.Mining()
portrait("Mining","Interface\\Icons\\Trade_Mining")
assert(W.db.job=="Mining" and not pcall(find,"Copper Modulator","label"))
slots[1]=164
send("SKILL_LINES_CHANGED")
advance(.6)
assert(W.db.job==W.myJobs and W.visibleJob("Blacksmithing"),"changing one of two skills resets the default")
slots[1],slots[2]=171,182
send("SKILL_LINES_CHANGED")
advance(.6)
assert(W.db.job=="Alchemy" and pick:IsVisible() and not pick.options[W.myJobs])
GetProfessions=function() return nil,2,nil,nil,5 end
send("SKILL_LINES_CHANGED")
advance(.6)
assert(W.defaultJob=="All professions" and W.db.job==W.defaultJob,"no crafting skills starts in the full catalog")
W.setTab(2)
portrait("Workshop","Interface\\Icons\\INV_Misc_Book_09")
assert(not W.visibleJob("Blacksmithing") and not W.visibleJob("Alchemy"),"old scans cannot grant professions")
assert(#W.jobOptions==#W.jobs and not pick.options[W.myJobs])
GetProfessions,GetProfessionInfo=nil,nil
W.refreshJobs()
assert(W.defaultJob=="Blacksmithing" and W.jobOptions[1]=="Blacksmithing","offline scans restore the learned picker order")
print("Passed profession defaults, catalog browsing, search, reopen and rescan checks.")
